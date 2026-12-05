module Health
  module Categories
    class Reproducibility < Health::Category
      KEY = "reproducibility"

      def call
        unless snapshot.available?("tree")
          return unavailable_result(
            summary: "The repository tree was unavailable, so reproducibility cannot be inspected.",
            detail: "GitHub did not return a file tree for this repository.",
            signals: {}
          )
        end

        inspection = ::Reproducibility::Inspector.new(snapshot).call
        checks = inspection.checks
        base = checks.select(&:scored?).sum(&:points)
        execution = latest_execution
        verified = execution&.outcome_verified? == true
        failed_execution = execution&.outcome_failed? == true

        cap_applied = false
        if verified
          score = [ base + 10, 100 ].min
        elsif failed_execution
          score = [ [ base - 25, 0 ].max, 55 ].min
        else
          score = [ base, 60 ].min
          cap_applied = base > 60
        end

        status_map = { "passed" => "supports", "warning" => "info", "failed" => "concerns" }
        evidence = checks.map do |check|
          evidence(
            label: check.name,
            detail: check.summary,
            source: "forgeboard",
            status: status_map.fetch(check.status, "info")
          )
        end

        if execution
          evidence << evidence(
            label: "Isolated execution",
            detail: "#{execution.outcome_label} — #{execution.summary.presence || "no execution summary"}.",
            source: "verification",
            status: verified ? "supports" : "concerns",
            observed_at: execution.finished_at
          )
        else
          evidence << evidence(
            label: "Isolated execution",
            detail: "No isolated build or test execution has been completed. Inspection alone cannot prove reproducibility.",
            source: "forgeboard",
            status: "info"
          )
        end

        if cap_applied
          evidence << evidence(
            label: "Score cap",
            detail: "Inspection-only evidence is capped at 60 until an isolated execution succeeds.",
            source: "forgeboard",
            status: "info"
          )
        end

        summary = if verified
          "Structural evidence scored #{base}/#{inspection.summary["max_score"]}; an isolated execution succeeded."
        elsif failed_execution
          "Structural evidence scored #{base}/#{inspection.summary["max_score"]}; the latest isolated execution failed, capping the category at 55."
        else
          "Structural evidence scored #{base}/#{inspection.summary["max_score"]}; no isolated execution has verified reproducibility#{cap_applied ? ", capping the category at 60" : ""}."
        end

        result(
          score: score,
          summary: summary,
          evidence: evidence,
          signals: {
            "base_score" => base,
            "max_score" => inspection.summary["max_score"],
            "checks" => checks.map { |check| { "key" => check.key, "status" => check.status, "points" => check.points, "weight" => check.weight } },
            "cap_applied" => cap_applied,
            "verified" => verified,
            "failed_execution" => failed_execution,
            "execution_outcome" => execution&.outcome,
            "test_command" => inspection.summary["test_command"],
            "container_paths" => inspection.summary["container_paths"]
          },
          verified: verified
        )
      end
    end
  end
end
