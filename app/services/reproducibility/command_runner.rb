module Reproducibility
  # Runs an argv array without a shell on the host and captures bounded,
  # redacted output. Commands that run inside the container are explicitly
  # wrapped in the container's shell by the Processor.
  class CommandRunner
    MAX_OUTPUT_BYTES = 20_000
    Result = Struct.new(
      :command, :output, :exit_status, :duration_ms, :timed_out, :truncated, keyword_init: true
    ) do
      def success?
        !timed_out && exit_status == 0
      end
    end

    def initialize(default_timeout: nil)
      @default_timeout = default_timeout || ENV.fetch("FORGEBOARD_REPRO_TIMEOUT", "300").to_i
    end

    def run(*argv, timeout: nil, env: {})
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      limit = (timeout || @default_timeout).to_i.clamp(5, 1_800)
      stdout = +""
      stderr = +""
      status = nil
      timed_out = false

      Open3.popen3(env, *argv, pgroup: true) do |stdin, out, err, wait_thread|
        stdin.close
        readers = [ out, err ].map { |io| Thread.new { io.read } }

        begin
          Timeout.timeout(limit) { status = wait_thread.value }
        rescue Timeout::Error
          timed_out = true
          terminate(wait_thread.pid)
        ensure
          readers.each { |reader| reader.join(5) }
          stdout = readers[0].value.to_s
          stderr = readers[1].value.to_s
        end
      end

      combined = [ stdout, stderr ].reject(&:empty?).join("\n")
      redacted = Redaction.call(combined)
      truncated = redacted.bytesize > MAX_OUTPUT_BYTES
      redacted = redacted.byteslice(0, MAX_OUTPUT_BYTES).to_s if truncated
      duration_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round

      Result.new(
        command: argv.join(" "),
        output: redacted,
        exit_status: status&.exitstatus,
        duration_ms: duration_ms,
        timed_out: timed_out,
        truncated: truncated
      )
    rescue Errno::ENOENT => error
      Result.new(
        command: argv.join(" "),
        output: "Command unavailable: #{error.message}",
        exit_status: nil,
        duration_ms: 0,
        timed_out: false,
        truncated: false
      )
    end

    private

      def terminate(pid)
        Process.kill("TERM", -pid)
        sleep 1
        Process.kill("KILL", -pid)
      rescue Errno::ESRCH
        # The process already exited.
      end
  end
end
