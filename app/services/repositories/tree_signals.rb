module Repositories
  # Reduces a GitHub git tree into the facts Forgeboard needs for analysis.
  # The full tree can contain tens of thousands of entries; storing only these
  # signals keeps snapshots small and analysis deterministic.
  class TreeSignals
    MANIFEST_BASENAMES = %w[
      Gemfile package.json requirements.txt pyproject.toml Cargo.toml go.mod
      pom.xml build.gradle build.gradle.kts settings.gradle composer.json
      mix.exs deno.json Pipfile
    ].freeze
    MANIFEST_EXTENSIONS = %w[.gemspec .csproj .sln .fsproj].freeze
    LOCKFILE_BASENAMES = %w[
      Gemfile.lock package-lock.json yarn.lock pnpm-lock.yaml bun.lockb bun.lock
      requirements.txt poetry.lock Pipfile.lock Cargo.lock go.sum composer.lock mix.lock
      gradle.lockfile uv.lock deno.lock
    ].freeze
    TEST_CONFIG_BASENAMES = %w[
      .rspec jest.config.js jest.config.ts jest.config.cjs vitest.config.js
      vitest.config.ts pytest.ini phpunit.xml playwright.config.ts
      playwright.config.js cypress.config.ts cypress.config.js
      karma.conf.js .mocharc.yml .mocharc.json tox.ini
    ].freeze
    TEST_CONFIG_PATHS = %w[
      spec/spec_helper.rb spec/rails_helper.rb test/test_helper.rb
      tests/conftest.py
    ].freeze
    COMMUNITY_PREFIXES = {
      "readme" => /\Areadme(?:\..*)?\z/i,
      "license" => /\A(?:license|licence|copying)(?:\..*)?\z/i,
      "contributing" => /\Acontributing(?:\..*)?\z/i,
      "code_of_conduct" => /\Acode_of_conduct(?:\..*)?\z/i,
      "security" => /\Asecurity(?:\..*)?\z/i,
      "changelog" => /\A(?:changelog|changes|history|releases)(?:\..*)?\z/i,
      "authors" => /\Aauthors(?:\..*)?\z/i,
      "architecture" => /\Aarchitecture(?:\..*)?\z/i
    }.freeze
    TEST_FILE_PATTERN = /(?:
      _spec\.rb |
      _test\.rb |
      \.(?:test|spec)\.[cm]?[jt]sx? |
      _test\.go |
      Test\.java |
      _test\.py |
      \Atest_.+\.py
    )\z/x
    TEST_PATH_PATTERN = %r{(?:\A|/)(?:spec|test|tests|__tests__|cypress|playwright|e2e)/}i

    def initialize(entries:, truncated: false)
      @entries = Array(entries)
      @truncated = truncated
    end

    def call
      paths = @entries.filter_map do |entry|
        next unless entry.is_a?(Hash)
        next unless entry["type"].nil? || entry["type"] == "blob"

        path = entry["path"].to_s
        path unless path.empty?
      end

      community = community_files(paths)
      test_paths = paths.select { |path| test_file?(path) }
      workflow_paths = paths.select { |path| workflow?(path) }.sort.first(30)
      manifests = paths.select { |path| manifest?(path) }.sort
      lockfiles = paths.select { |path| lockfile?(path) }.sort
      docker_paths = paths.select { |path| container_definition?(path) }.sort
      docs_paths = paths.select { |path| documentation_path?(path) }.sort

      {
        "total_files" => paths.size,
        "truncated" => @truncated,
        "test_file_count" => test_paths.size,
        "test_files" => test_paths.sort.first(60),
        "test_config_paths" => test_config_paths(paths),
        "workflow_paths" => workflow_paths,
        "manifests" => manifests.first(40),
        "lockfiles" => lockfiles.first(40),
        "docker_paths" => docker_paths.first(20),
        "community" => community,
        "docs_paths" => docs_paths.first(40),
        "docs_file_count" => docs_paths.size,
        "dependabot" => community["dependabot"],
        "renovate" => community["renovate"],
        "top_level_directories" => top_level_directories(paths)
      }
    end

    private

      def test_file?(path)
        File.basename(path).match?(TEST_FILE_PATTERN) || path.match?(TEST_PATH_PATTERN)
      end

      def workflow?(path)
        path.start_with?(".github/workflows/") && path.match?(/\.ya?ml\z/i)
      end

      def manifest?(path)
        basename = File.basename(path)
        MANIFEST_BASENAMES.include?(basename) ||
          MANIFEST_EXTENSIONS.any? { |extension| basename.end_with?(extension) }
      end

      def lockfile?(path)
        LOCKFILE_BASENAMES.include?(File.basename(path))
      end

      def container_definition?(path)
        basename = File.basename(path)
        basename.match?(/\A(?:dockerfile|containerfile)/i) ||
          basename.match?(/\A(?:docker-)?compose.*\.ya?ml\z/i) ||
          path.start_with?(".devcontainer/")
      end

      def documentation_path?(path)
        path.start_with?("docs/", "doc/") ||
          File.basename(path).match?(COMMUNITY_PREFIXES["architecture"])
      end

      def test_config_paths(paths)
        paths.select do |path|
          TEST_CONFIG_BASENAMES.include?(File.basename(path)) || TEST_CONFIG_PATHS.include?(path)
        end.sort.first(20)
      end

      def community_files(paths)
        result = {}
        COMMUNITY_PREFIXES.each_key do |key|
          match = paths
            .select { |path| path.count("/").zero? && File.basename(path).match?(COMMUNITY_PREFIXES[key]) }
            .sort
            .first
          result[key] = match if match
        end
        dependabot = paths.find { |path| path.match?(%r{\A\.github/dependabot\.ya?ml\z}) }
        renovate = paths.find { |path| path.match?(%r{\A(?:\.github/)?renovate\.json5?\z}) }
        result["dependabot"] = dependabot if dependabot
        result["renovate"] = renovate if renovate
        result
      end

      def top_level_directories(paths)
        paths.filter_map { |path| path.split("/").first if path.include?("/") }
             .uniq.sort.first(40)
      end
  end
end
