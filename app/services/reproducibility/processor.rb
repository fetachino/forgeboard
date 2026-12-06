module Reproducibility
  # Orchestrates one verification run: inspection always happens, isolated
  # execution only when explicitly requested and permitted by the sandbox
  # policy. Failures become recorded evidence, never silent successes.
  class Processor
    MAX_CLONE_SECONDS = 180

    def initialize(run, sandbox: Sandbox.new, runner: CommandRunner.new, clock: Time)
      @run = run
      @repository = run.repository
      @sandbox = sandbox
      @runner = runner
      @clock = clock
      @position = 0
    end

    def call
      @run.update!(status: "running", started_at: now, error_message: nil, finished_at: nil, outcome: nil)
      snapshot = @repository.latest_snapshot

      if snapshot.nil?
        finish_with_error("This repository has no snapshot yet. Sync it before requesting verification.")
        return @run
      end

      inspection = Inspector.new(snapshot).call
      record_inspection_steps(inspection)

      outcome = "inspection_only"
      summary_parts = [ inspection_summary(inspection) ]

      if @run.isolated_execution?
        availability = @sandbox.availability_for(@repository)
        if availability.available
          execution = execute(snapshot)
          outcome = execution[:outcome]
          summary_parts << execution[:summary]
          @run.commit_sha = execution[:commit_sha] if execution[:commit_sha].present?
        else
          record_step(
            name: "Isolated execution",
            kind: "command",
            status: "unavailable",
            output: availability.reason,
            details: { "reason" => availability.reason }
          )
          outcome = "unavailable"
          summary_parts << "Isolated execution was not available: #{availability.reason}"
        end
      end

      counts = step_counts
      @run.update!(
        status: "completed",
        outcome: outcome,
        summary: summary_parts.join(" "),
        checks_passed: counts[:passed],
        checks_failed: counts[:failed],
        checks_unavailable: counts[:unavailable],
        finished_at: now,
        duration_ms: duration_ms,
        commit_sha: @run.commit_sha.presence || snapshot.commit_sha,
        configuration: {
          "image" => @sandbox.image,
          "network" => @sandbox.network,
          "sandbox" => @sandbox.attestation,
          "build_command" => @run.build_command,
          "test_command" => @run.test_command
        }
      )
      analyze_later
      @run
    rescue => error
      Rails.logger.error("[forgeboard] verification run #{@run.id} failed: #{error.class}: #{error.message}")
      finish_with_error(error.message)
      @run
    end

    private

      def execute(snapshot)
        branch = @repository.default_branch.presence || "main"
        commit_sha = nil
        Dir.mktmpdir("forgeboard-verify-#{@run.id}-") do |directory|
          clone = @runner.run(
            "git", "clone", "--depth", "1", "--branch", branch,
            "https://github.com/#{@repository.full_name}.git", directory,
            timeout: MAX_CLONE_SECONDS,
            env: { "GIT_TERMINAL_PROMPT" => "0" }
          )
          record_command_result("Clone repository", clone)
          unless clone.success?
            return { outcome: "failed", summary: "The repository could not be cloned, so isolated execution did not start.", commit_sha: nil }
          end

          revision = @runner.run("git", "-C", directory, "rev-parse", "HEAD", timeout: 30)
          commit_sha = revision.output.to_s.strip if revision.success? && !revision.timed_out
          @run.update_columns(commit_sha: commit_sha) if commit_sha.present?

          commands = []
          commands << [ "Build command", @run.build_command ] if @run.build_command.present?
          commands << [ "Test command", @run.test_command ] if @run.test_command.present?

          if commands.empty?
            record_step(name: "Isolated execution", kind: "command", status: "unavailable",
                        output: "No build or test command was provided.")
            return { outcome: "unavailable", summary: "No build or test command was provided, so nothing ran in the container.", commit_sha: commit_sha }
          end

          failed = false
          commands.each_with_index do |(label, command), index|
            container_name = "forgeboard-verify-#{@run.id}-#{index}"
            result = @runner.run(
              *@sandbox.docker_command(workdir: directory, command: command, name: container_name),
              timeout: ENV.fetch("FORGEBOARD_REPRO_TIMEOUT", "300").to_i
            )
            record_command_result(label, result, command: command)
            failed = true unless result.success?
          end

          if failed
            { outcome: "failed", summary: "An isolated build or test command failed. See the captured output for evidence.", commit_sha: commit_sha }
          else
            { outcome: "verified", summary: "An isolated build/test execution completed successfully in a network-restricted container.", commit_sha: commit_sha }
          end
        end
      end

      def record_inspection_steps(inspection)
        inspection.checks.each do |check|
          status = if check.passed? then "passed" elsif check.warning? then "warning" else "failed" end
          record_step(
            name: check.name,
            kind: "inspection",
            status: status,
            output: check.summary,
            details: check.details
          )
        end
      end

      def record_command_result(label, result, command: nil)
        record_step(
          name: label,
          kind: "command",
          status: result.success? ? "passed" : "failed",
          command: command || result.command,
          exit_status: result.exit_status,
          duration_ms: result.duration_ms,
          output: result.output,
          details: {
            "timed_out" => result.timed_out,
            "truncated" => result.truncated
          }
        )
      end

      def record_step(name:, kind:, status:, output: nil, command: nil, exit_status: nil,
                      duration_ms: nil, details: {})
        @position += 1
        @run.steps.create!(
          name: name,
          kind: kind,
          status: status,
          position: @position,
          command: command,
          exit_status: exit_status,
          duration_ms: duration_ms,
          output: output,
          details: details,
          started_at: now,
          finished_at: now
        )
      end

      def inspection_summary(inspection)
        summary = inspection.summary
        "Inspection found #{summary["passed"]} passing check(s), #{summary["warnings"]} warning(s) and #{summary["failed"]} failed check(s)."
      end

      def step_counts
        steps = @run.steps.reload
        {
          passed: steps.count { |step| step.status == "passed" },
          failed: steps.count { |step| step.status == "failed" },
          unavailable: steps.count { |step| step.status == "unavailable" }
        }
      end

      def finish_with_error(message)
        @run.update!(
          status: "failed",
          outcome: "failed",
          summary: "Verification could not be completed.",
          error_message: message.to_s.truncate(2_000),
          finished_at: now,
          duration_ms: duration_ms
        )
        analyze_later
      end

      def analyze_later
        AnalyzeRepositoryJob.perform_later(@repository.id)
      rescue ActiveJob::EnqueueError => error
        Rails.logger.warn("[forgeboard] could not enqueue analysis after verification: #{error.message}")
      end

      def duration_ms
        return nil unless @run.started_at

        ((now - @run.started_at) * 1000).round
      end

      def now
        @clock.respond_to?(:call) ? @clock.call : Time.current
      end
  end
end
