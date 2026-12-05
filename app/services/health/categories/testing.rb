module Health
  module Categories
    class Testing < Health::Category
      KEY = "testing"

      def call
        tree = payload.fetch("tree", {})
        testing = payload.fetch("testing", {})

        unless snapshot.available?("tree") && tree.key?("test_file_count")
          return unavailable_result(
            summary: "The repository tree was unavailable, so test evidence cannot be measured.",
            detail: "GitHub did not return a file tree for this repository.",
            signals: {}
          )
        end

        test_count = testing["test_file_count"].to_i
        framework = testing["framework"].presence || "Unknown"
        configs = Array(testing["configuration_files"])
        ci_commands = Array(testing["ci_test_commands"])
        detected_command = testing["detected_test_command"]
        readme_guidance = testing["test_instructions_in_readme"] == true
        execution = latest_execution
        verified = execution&.outcome_verified? == true
        failed_execution = execution&.outcome_failed? == true

        files_points = if test_count >= 10 then 35 elsif test_count.positive? then 25 else 0 end
        framework_points = framework != "Unknown" || configs.any? ? 15 : 0
        ci_points = if ci_commands.any? then 20 elsif detected_command.present? then 10 else 0 end
        docs_points = readme_guidance ? 10 : 0
        execution_points = verified ? 20 : 0
        score = files_points + framework_points + ci_points + docs_points + execution_points

        evidence = [
          evidence(
            label: "Test files",
            detail: test_count.positive? ? "#{test_count} test file path(s) detected in the repository tree." : "No test files were detected in the repository tree.",
            status: test_count.positive? ? "supports" : "concerns"
          ),
          evidence(
            label: "Test framework",
            detail: framework == "Unknown" ? "The test framework could not be inferred from repository files." : "#{framework} inferred from repository files.",
            source: "forgeboard",
            status: framework == "Unknown" ? "info" : "supports"
          ),
          evidence(
            label: "CI test command",
            detail: ci_commands.any? ? "Workflow files run: #{ci_commands.join(", ")}." : (detected_command.present? ? "Tests are detectable (#{detected_command}) but no CI test command was found." : "No test command was detected in CI."),
            source: "forgeboard",
            status: ci_commands.any? ? "supports" : "concerns"
          ),
          evidence(
            label: "README testing guidance",
            detail: readme_guidance ? "README explains how to run tests." : "README has no testing instructions.",
            source: "forgeboard",
            status: readme_guidance ? "supports" : "info"
          )
        ]

        if execution
          evidence << evidence(
            label: "Isolated execution",
            detail: "#{execution.mode == "isolated_execution" ? "Isolated run" : "Verification run"} finished #{relative_time(execution.finished_at)} with outcome #{execution.outcome_label.downcase}.",
            source: "verification",
            status: verified ? "supports" : "concerns",
            observed_at: execution.finished_at
          )
        else
          evidence << evidence(
            label: "Isolated execution",
            detail: "Tests have not been executed in Forgeboard's isolated verification environment. Detection is not proof that they pass.",
            source: "forgeboard",
            status: "info"
          )
        end

        summary = if test_count.zero?
          "No test files detected; CI test command #{ci_commands.any? ? "is present" : "is absent"} and no isolated execution has verified tests."
        else
          "#{test_count} test file(s) detected (#{framework}); #{ci_commands.any? ? "CI runs #{ci_commands.first}" : "no CI test command found"}; #{verified ? "isolated execution verified" : "not executed in isolation"}."
        end

        result(
          score: score,
          summary: summary,
          evidence: evidence,
          signals: {
            "test_file_count" => test_count,
            "framework" => framework,
            "configuration_files" => configs,
            "ci_test_commands" => ci_commands,
            "detected_test_command" => detected_command,
            "readme_testing_guidance" => readme_guidance,
            "verified" => verified,
            "latest_execution_outcome" => execution&.outcome,
            "latest_execution_at" => execution&.finished_at&.utc&.iso8601,
            "files_points" => files_points,
            "framework_points" => framework_points,
            "ci_points" => ci_points,
            "docs_points" => docs_points,
            "execution_points" => execution_points
          },
          availability: snapshot.available?("tree") ? "available" : "partial",
          verified: verified
        )
      end
    end
  end
end
