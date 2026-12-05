require "yaml"

module Workflows
  # Parses GitHub Actions workflow files to extract the commands CI actually
  # runs. This is evidence for both CI reliability and reproducibility.
  class Analyzer
    MAX_FILE_BYTES = 80_000
    TEST_COMMANDS = {
      "bundle exec rspec" => /\bbundle exec rspec\b/,
      "bin/rails test" => /\bbin\/rails test\b/,
      "rails test" => /(?<!bin\/)\brails test\b/,
      "npm test" => /\bnpm (?:run )?test\b/,
      "yarn test" => /\byarn (?:run )?test\b/,
      "pnpm test" => /\bpnpm (?:run )?test\b/,
      "pytest" => /\bpytest\b/,
      "go test" => /\bgo test\b/,
      "cargo test" => /\bcargo test\b/,
      "mix test" => /\bmix test\b/,
      "dotnet test" => /\bdotnet test\b/,
      "phpunit" => /\b(?:vendor\/bin\/phpunit|phpunit)\b/,
      "maven test" => /\bmvn\b[^\n]*\btest\b/,
      "gradle test" => /\b(?:gradlew|gradle)\b[^\n]*\btest\b/
    }.freeze
    INSTALL_COMMANDS = {
      "bundle install" => /\bbundle (?:install|check)\b/,
      "npm install" => /\bnpm (?:ci|install)\b/,
      "yarn install" => /\byarn install\b/,
      "pnpm install" => /\bpnpm install\b/,
      "pip install" => /\bpip install\b/,
      "poetry install" => /\bpoetry install\b/,
      "go mod download" => /\bgo mod download\b/,
      "cargo fetch" => /\bcargo (?:fetch|build)\b/
    }.freeze
    BUILD_COMMANDS = {
      "rails assets:precompile" => /\bassets:precompile\b/,
      "npm run build" => /\bnpm run build\b/,
      "yarn build" => /\byarn build\b/,
      "pnpm build" => /\bpnpm (?:run )?build\b/,
      "go build" => /\bgo build\b/,
      "cargo build" => /\bcargo build\b/,
      "maven package" => /\bmvn\b[^\n]*\bpackage\b/,
      "gradle build" => /\b(?:gradlew|gradle)\b[^\n]*\bbuild\b/
    }.freeze

    def initialize(files:)
      @files = Array(files)
    end

    def call
      analyzed = @files.first(15).map { |file| analyze(file) }
      test_commands = analyzed.flat_map { |file| file["test_commands"] }.uniq
      install_commands = analyzed.flat_map { |file| file["install_commands"] }.uniq
      build_commands = analyzed.flat_map { |file| file["build_commands"] }.uniq

      {
        "available" => true,
        "configured" => analyzed.size,
        "files" => analyzed,
        "test_commands" => test_commands,
        "install_commands" => install_commands,
        "build_commands" => build_commands,
        "triggers" => analyzed.flat_map { |file| file["triggers"] }.uniq
      }
    end

    private

      def analyze(file)
        path = file["path"].to_s
        content = file["content"].to_s
        content = content.byteslice(0, MAX_FILE_BYTES).to_s if content.bytesize > MAX_FILE_BYTES
        document = parse(content)
        runs = extract_runs(document)
        commands = runs.flat_map { |run| run.lines.map(&:strip) }
        commands = commands.reject { |line| line.empty? || line.start_with?("#") }

        {
          "path" => path,
          "name" => document["name"].presence || File.basename(path, ".*"),
          "triggers" => normalize_triggers(document),
          "test_commands" => match_commands(commands, TEST_COMMANDS),
          "install_commands" => match_commands(commands, INSTALL_COMMANDS),
          "build_commands" => match_commands(commands, BUILD_COMMANDS),
          "step_count" => runs.size
        }
      end

      def parse(content)
        parsed = YAML.safe_load(content, permitted_classes: [], aliases: false)
        parsed.is_a?(Hash) ? parsed : {}
      rescue Psych::Exception
        {}
      end

      def extract_runs(document)
        jobs = document["jobs"]
        return [] unless jobs.is_a?(Hash)

        jobs.values.flat_map do |job|
          next [] unless job.is_a?(Hash) && job["steps"].is_a?(Array)

          job["steps"].filter_map do |step|
            run = step["run"] if step.is_a?(Hash)
            run.is_a?(String) ? run : nil
          end
        end
      end

      def normalize_triggers(document)
        triggers = document["on"] || document[true]
        triggers =
          case triggers
          when String, Symbol then [ triggers.to_s ]
          when Array then triggers.map(&:to_s)
          when Hash then triggers.keys.map(&:to_s)
          else []
          end
        triggers.reject { |trigger| trigger == "true" }
      end

      def match_commands(lines, patterns)
        patterns.filter_map do |label, pattern|
          label if lines.any? { |line| line.match?(pattern) }
        end
      end
  end
end
