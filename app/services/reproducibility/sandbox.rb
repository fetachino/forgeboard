module Reproducibility
  # Decides whether isolated execution may run and builds the hardened Docker
  # command. Execution is opt-in, allowlisted, public-repository-only and
  # network-isolated by default.
  class Sandbox
    Availability = Struct.new(:available, :reason, keyword_init: true)

    def self.execution_enabled?
      ENV["FORGEBOARD_REPRO_EXECUTION"] == "enabled"
    end

    def self.configured?
      execution_enabled? && ENV["FORGEBOARD_REPRO_ALLOWED_REPOS"].to_s.strip.present?
    end

    def initialize(docker_bin: nil)
      @docker_bin = docker_bin.presence || ENV.fetch("FORGEBOARD_REPRO_DOCKER_BIN", "docker")
    end

    def availability_for(repository)
      return Availability.new(available: false, reason: "Isolated execution is disabled. Set FORGEBOARD_REPRO_EXECUTION=enabled to opt in.") unless self.class.execution_enabled?
      return Availability.new(available: false, reason: "Isolated execution is limited to public repositories.") if repository.private?

      unless allowed?(repository)
        return Availability.new(
          available: false,
          reason: "This repository is not on FORGEBOARD_REPRO_ALLOWED_REPOS. Add #{repository.full_name} to the allowlist."
        )
      end

      unless docker_available?
        return Availability.new(available: false, reason: "The Docker CLI or Docker daemon is not available to the worker.")
      end

      Availability.new(available: true, reason: nil)
    end

    def image
      candidate = ENV.fetch("FORGEBOARD_REPRO_IMAGE", "ruby:3.4-slim")
      candidate.match?(/\A[a-zA-Z0-9][a-zA-Z0-9_.\/:@-]*\z/) ? candidate : "ruby:3.4-slim"
    end

    def network
      ENV["FORGEBOARD_REPRO_NETWORK"] == "bridge" ? "bridge" : "none"
    end

    def docker_command(workdir:, command:, name:)
      [
        @docker_bin, "run", "--rm",
        "--name", name,
        "--pull=missing",
        "--network", network,
        "--cap-drop", "ALL",
        "--security-opt", "no-new-privileges",
        "--pids-limit", "256",
        "--memory", ENV.fetch("FORGEBOARD_REPRO_MEMORY", "2g"),
        "--cpus", ENV.fetch("FORGEBOARD_REPRO_CPUS", "1.0"),
        "-v", "#{workdir}:/workspace:rw",
        "-w", "/workspace",
        "-e", "HOME=/tmp",
        "-e", "CI=true",
        image,
        "sh", "-lc", command
      ]
    end

    def docker_available?
      return @docker_available unless @docker_available.nil?

      @docker_available = begin
        output, status = Timeout.timeout(5) do
          Open3.capture2e(@docker_bin, "version", "--format", "{{.Server.Version}}")
        end
        status.success? && output.present?
      rescue StandardError
        false
      end
    end

    private

      def allowed?(repository)
        allowed = ENV.fetch("FORGEBOARD_REPRO_ALLOWED_REPOS", "")
                     .split(",")
                     .map { |value| value.strip.downcase }
                     .reject(&:empty?)
        return false if allowed.empty?

        allowed.include?("*") || allowed.include?(repository.full_name.downcase)
      end
  end
end
