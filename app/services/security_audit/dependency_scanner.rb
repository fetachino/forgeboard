require "json"

module SecurityAudit
  # Extracts concrete dependency versions from the lockfiles in a repository
  # tree. The parser is deliberately conservative: an unsupported file is
  # reported as skipped rather than guessed at.
  class DependencyScanner
    MAX_FILES = 8
    Package = OsvClient::Package

    Result = Struct.new(:packages, :parsed_files, :skipped_files, keyword_init: true)

    PARSERS = {
      "Gemfile.lock" => :parse_gemfile_lock,
      "package-lock.json" => :parse_package_lock,
      "yarn.lock" => :parse_yarn_lock,
      "pnpm-lock.yaml" => :parse_pnpm_lock,
      "requirements.txt" => :parse_requirements,
      "Pipfile.lock" => :parse_pipfile_lock,
      "poetry.lock" => :parse_poetry_lock,
      "uv.lock" => :parse_poetry_lock,
      "Cargo.lock" => :parse_cargo_lock,
      "go.sum" => :parse_go_sum,
      "composer.lock" => :parse_composer_lock,
      "mix.lock" => :parse_mix_lock,
      "gradle.lockfile" => :parse_gradle_lock
    }.freeze

    def initialize(file_texts:)
      @file_texts = file_texts.to_h
    end

    def call
      packages = []
      parsed = []
      skipped = []

      @file_texts.first(MAX_FILES).each do |path, content|
        parser = PARSERS[File.basename(path.to_s)]
        next skipped << path.to_s if parser.nil? || content.blank?

        found = send(parser, content, path.to_s)
        next skipped << path.to_s if found.empty?

        parsed << path.to_s
        packages.concat(found)
      end

      Result.new(
        packages: packages.uniq { |package| package.key },
        parsed_files: parsed,
        skipped_files: skipped
      )
    end

    private

      def package(name, version, ecosystem, path)
        name = name.to_s.strip
        version = version.to_s.strip.sub(/\Av/, "")
        return nil if name.empty? || version.empty? || version.match?(/[*^~<>|\s]/)

        Package.new(ecosystem: ecosystem, name: name, version: version, path: path)
      end

      def parse_gemfile_lock(content, path)
        content.lines.filter_map do |line|
          match = line.match(/\A {4}([^\s(]+) \(([^\)]+)\)/)
          package(match[1], match[2], "RubyGems", path) if match
        end
      end

      def parse_package_lock(content, path)
        data = JSON.parse(content)
        entries = data["packages"].is_a?(Hash) ? data["packages"] : data["dependencies"]
        return [] unless entries.is_a?(Hash)

        entries.filter_map do |key, value|
          next if key.blank? || !value.is_a?(Hash)

          name = key.to_s.include?("node_modules/") ? key.to_s.split("node_modules/").last : key.to_s
          package(name, value["version"], "npm", path)
        end
      rescue JSON::ParserError
        []
      end

      def parse_yarn_lock(content, path)
        content.scan(/^"?((?:@[^\/\s"]+\/)?[^@\s"]+)@[^:\n]+:\n\s+version[: ]+"?([^"\n]+)"?/).filter_map do |name, version|
          package(name, version.to_s.sub(/\(.*\z/, ""), "npm", path)
        end
      end

      def parse_pnpm_lock(content, path)
        content.scan(/^\s{2}\/((?:@[^\/]+\/)?[^@\/]+)@([^:\s]+):/).filter_map do |name, version|
          package(name, version, "npm", path)
        end
      end

      def parse_requirements(content, path)
        content.lines.filter_map do |line|
          match = line.match(/\A\s*([A-Za-z0-9_.-]+)(?:\[[^\]]+\])?==([^\s;#]+)/)
          package(match[1], match[2], "PyPI", path) if match
        end
      end

      def parse_pipfile_lock(content, path)
        data = JSON.parse(content)
        [ data["default"], data["develop"] ].compact.flat_map(&:to_a).filter_map do |name, value|
          version = value.is_a?(Hash) ? value["version"].to_s.delete_prefix("==") : value
          package(name, version, "PyPI", path)
        end
      rescue JSON::ParserError
        []
      end

      def parse_poetry_lock(content, path)
        content.split("[[package]]").filter_map do |block|
          name = block[/^name = "([^"]+)"/, 1]
          version = block[/^version = "([^"]+)"/, 1]
          package(name, version, "PyPI", path) if name && version
        end
      end

      def parse_cargo_lock(content, path)
        content.split("[[package]]").filter_map do |block|
          name = block[/^name = "([^"]+)"/, 1]
          version = block[/^version = "([^"]+)"/, 1]
          package(name, version, "crates.io", path) if name && version
        end
      end

      def parse_go_sum(content, path)
        content.lines.filter_map do |line|
          match = line.match(/\A(\S+) v([^\s]+) h1:/)
          next if match && match[2].end_with?("/go.mod")

          package(match[1], match[2], "Go", path) if match
        end
      end

      def parse_composer_lock(content, path)
        data = JSON.parse(content)
        [ data["packages"], data["packages-dev"] ].compact.flatten.filter_map do |entry|
          package(entry["name"], entry["version"], "Packagist", path) if entry.is_a?(Hash)
        end
      rescue JSON::ParserError
        []
      end

      def parse_mix_lock(content, path)
        content.scan(/"([^"]+)": \{:hex, :[^,]+, "([^"]+)"/).filter_map do |name, version|
          package(name, version, "Hex", path)
        end
      end

      def parse_gradle_lock(content, path)
        content.lines.filter_map do |line|
          match = line.match(/\A([^:#\s]+):([^:\s]+):([^=\s]+)=/)
          package("#{match[1]}:#{match[2]}", match[3], "Maven", path) if match
        end
      end
  end
end
