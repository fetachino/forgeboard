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

    def self.strong_isolation_required?
      ENV["FORGEBOARD_REPRO_REQUIRE_STRONG_ISOLATION"] == "true"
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

      unless runtime_available?
        return Availability.new(
          available: false,
          reason: "The configured container runtime #{runtime} is not registered with Docker."
        )
      end

      if self.class.strong_isolation_required? && !strong_isolation?
        return Availability.new(
          available: false,
          reason: "Strong isolation is required, but FORGEBOARD_REPRO_RUNTIME is #{runtime.presence || "runc"}. Configure a gVisor or Kata runtime."
        )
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

    def runtime
      value = ENV.fetch("FORGEBOARD_REPRO_RUNTIME", "").to_s.strip
      value.match?(/\A[a-zA-Z0-9][a-zA-Z0-9_.-]*\z/) ? value.presence : nil
    end

    def strong_isolation?
      %w[runsc kata-runtime kata].include?(runtime)
    end

    def read_only_root?
      ENV.fetch("FORGEBOARD_REPRO_READ_ONLY", "true") == "true"
    end

    def run_as_user
      value = ENV.fetch("FORGEBOARD_REPRO_USER", "1000:1000")
      value.match?(/\A[0-9]+(?::[0-9]+)?\z/) ? value : "1000:1000"
    end

    def attestation
      {
        "runtime" => runtime.presence || "runc",
        "strong_isolation" => strong_isolation?,
        "network" => network,
        "root_filesystem" => read_only_root? ? "read-only" : "writable",
        "user" => run_as_user,
        "capabilities" => "all dropped",
        "no_new_privileges" => true,
        "pids_limit" => 256,
        "memory_limit" => ENV.fetch("FORGEBOARD_REPRO_MEMORY", "2g"),
        "cpu_limit" => ENV.fetch("FORGEBOARD_REPRO_CPUS", "1.0"),
        "command_policy" => "allowlisted, shell-control characters rejected"
      }
    end

    def docker_command(workdir:, command:, name:)
      argv = [
        @docker_bin, "run", "--rm",
        "--name", name,
        "--pull=missing",
        "--init",
        "--network", network,
        "--cap-drop", "ALL",
        "--security-opt", "no-new-privileges:true",
        "--pids-limit", "256",
        "--ulimit", "nofile=1024:1024",
        "--ulimit", "nproc=256:256",
        "--memory", ENV.fetch("FORGEBOARD_REPRO_MEMORY", "2g"),
        "--cpus", ENV.fetch("FORGEBOARD_REPRO_CPUS", "1.0"),
        "--user", run_as_user,
        "--hostname", "forgeboard-sandbox",
        "--workdir", "/workspace",
        "-v", "#{workdir}:/workspace:rw",
        "--tmpfs", "/tmp:rw,nosuid,nodev,size=512m",
        "--tmpfs", "/run:rw,nosuid,nodev,size=64m",
        "--tmpfs", "/var/tmp:rw,nosuid,nodev,size=256m",
        "-e", "HOME=/tmp",
        "-e", "TMPDIR=/tmp",
        "-e", "CI=true"
      ]
      argv += [ "--read-only" ] if read_only_root?
      argv += [ "--runtime", runtime ] if runtime.present?
      argv + [ image, "sh", "-lc", command ]
    end

    def runtime_available?
      return true if runtime.blank? || runtime == "runc"
      return @runtime_available unless @runtime_available.nil?

      @runtime_available = begin
        output, status = Timeout.timeout(5) do
          Open3.capture2e(@docker_bin, "info", "--format", "{{json .Runtimes}}")
        end
        status.success? && JSON.parse(output).key?(runtime)
      rescue StandardError
        false
      end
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
