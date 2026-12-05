module Reproducibility
  # Inspects a snapshot for the structural evidence a human would look for
  # before trying to rebuild a project. This is explicitly inspection only.
  class Inspector
    class Check
      attr_reader :key, :name, :status, :summary, :details, :points, :weight

      def initialize(key:, name:, status:, summary:, details: {}, points: 0, weight: 0)
        @key = key
        @name = name
        @status = status
        @summary = summary
        @details = details
        @points = points
        @weight = weight
      end

      def passed?
        status == "passed"
      end

      def warning?
        status == "warning"
      end

      def failed?
        status == "failed"
      end

      def scored?
        weight.positive?
      end
    end

    Result = Struct.new(:checks, :summary, keyword_init: true)

    def initialize(snapshot)
      @snapshot = snapshot
      @payload = snapshot.payload
    end

    def call
      tree = @payload.fetch("tree", {})
      documentation = @payload.fetch("documentation", {})
      testing = @payload.fetch("testing", {})
      workflows = @payload.fetch("workflows", {})
      readme = documentation.fetch("readme", {})

      containers = Array(tree["docker_paths"])
      dockerfiles = containers.select { |path| File.basename(path).match?(/\A(?:dockerfile|containerfile)/i) }
      compose_only = containers.any? && dockerfiles.empty?
      lockfiles = Array(tree["lockfiles"])
      manifests = Array(tree["manifests"])
      test_command = testing["detected_test_command"]
      test_count = testing["test_file_count"].to_i
      workflow_count = workflows["configured"].to_i
      install_guidance = readme["has_installation_instructions"] == true
      readme_present = readme["present"] == true

      checks = []

      checks << if dockerfiles.any?
        Check.new(
          key: "container_definition",
          name: "Container definition",
          status: "passed",
          summary: "Dockerfile found: #{dockerfiles.first(3).join(", ")}.",
          details: { "paths" => dockerfiles.first(10) },
          points: 20,
          weight: 20
        )
      elsif compose_only
        Check.new(
          key: "container_definition",
          name: "Container definition",
          status: "warning",
          summary: "Only a Compose or devcontainer definition was found; there is no Dockerfile.",
          details: { "paths" => containers.first(10) },
          points: 5,
          weight: 20
        )
      else
        Check.new(
          key: "container_definition",
          name: "Container definition",
          status: "failed",
          summary: "No Dockerfile, Containerfile or Compose definition was found.",
          points: 0,
          weight: 20
        )
      end

      checks << if lockfiles.any?
        Check.new(
          key: "lockfile",
          name: "Pinned dependencies",
          status: "passed",
          summary: "Lockfile found: #{lockfiles.first(3).join(", ")}.",
          details: { "paths" => lockfiles.first(10) },
          points: 15,
          weight: 15
        )
      else
        Check.new(
          key: "lockfile",
          name: "Pinned dependencies",
          status: "failed",
          summary: "No lockfile was found; dependency resolution is not pinned.",
          points: 0,
          weight: 15
        )
      end

      checks << if manifests.any?
        Check.new(
          key: "manifest",
          name: "Dependency manifest",
          status: "passed",
          summary: "Manifest found: #{manifests.first(3).join(", ")}.",
          details: { "paths" => manifests.first(10) },
          points: 10,
          weight: 10
        )
      else
        Check.new(
          key: "manifest",
          name: "Dependency manifest",
          status: "failed",
          summary: "No dependency manifest was found.",
          points: 0,
          weight: 10
        )
      end

      checks << if install_guidance
        Check.new(
          key: "installation_instructions",
          name: "Installation instructions",
          status: "passed",
          summary: "README documents installation or setup.",
          details: { "readme" => readme["path"] },
          points: 20,
          weight: 20
        )
      elsif readme_present
        Check.new(
          key: "installation_instructions",
          name: "Installation instructions",
          status: "warning",
          summary: "A README exists, but it does not include an installation section or common install commands.",
          details: { "readme" => readme["path"] },
          points: 8,
          weight: 20
        )
      else
        Check.new(
          key: "installation_instructions",
          name: "Installation instructions",
          status: "failed",
          summary: "No README or installation guidance was found.",
          points: 0,
          weight: 20
        )
      end

      checks << if workflow_count.positive?
        Check.new(
          key: "ci_workflow",
          name: "CI workflow",
          status: "passed",
          summary: "#{workflow_count} GitHub Actions workflow definition(s) found.",
          details: { "paths" => Array(tree["workflow_paths"]).first(10) },
          points: 10,
          weight: 10
        )
      else
        Check.new(
          key: "ci_workflow",
          name: "CI workflow",
          status: "failed",
          summary: "No GitHub Actions workflow definition was found.",
          points: 0,
          weight: 10
        )
      end

      checks << if test_command.present? && test_count.positive?
        Check.new(
          key: "test_command",
          name: "Test command",
          status: "passed",
          summary: "A test command was detected: #{test_command}.",
          details: { "command" => test_command, "test_files" => test_count },
          points: 15,
          weight: 15
        )
      elsif test_count.positive?
        Check.new(
          key: "test_command",
          name: "Test command",
          status: "warning",
          summary: "Test files exist, but no runnable test command was detected.",
          details: { "test_files" => test_count },
          points: 5,
          weight: 15
        )
      else
        Check.new(
          key: "test_command",
          name: "Test command",
          status: "failed",
          summary: "No test command or test files were detected.",
          points: 0,
          weight: 15
        )
      end

      scored = checks.select(&:scored?)
      summary = {
        "test_command" => test_command,
        "container_paths" => containers,
        "workflow_count" => workflow_count,
        "passed" => checks.count(&:passed?),
        "warnings" => checks.count(&:warning?),
        "failed" => checks.count(&:failed?),
        "base_score" => scored.sum(&:points),
        "max_score" => scored.sum(&:weight),
        "execution_enabled" => ENV["FORGEBOARD_REPRO_EXECUTION"] == "enabled"
      }

      Result.new(checks: checks, summary: summary)
    end
  end
end
