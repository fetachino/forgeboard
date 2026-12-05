module Health
  module Categories
    class Ci < Health::Category
      KEY = "ci"

      def call
        runs = repository.workflow_runs.completed.recent.limit(30).to_a
        workflows = payload.fetch("workflows", {})
        configured = workflows["configured"].to_i

        if runs.empty?
          reason = if !snapshot.available?("workflow_runs")
            "GitHub Actions run data was unavailable for this repository."
          elsif configured.zero?
            "No GitHub Actions workflows were found and no completed runs were returned."
          else
            "Workflows are configured, but GitHub returned no completed runs."
          end

          return unavailable_result(
            summary: "#{reason} CI reliability cannot be measured.",
            detail: reason,
            signals: { "workflows_configured" => configured }
          )
        end

        decisive = runs.select { |run| run.successful? || run.failed? }
        if decisive.empty?
          return unavailable_result(
            summary: "Completed runs exist, but none succeeded or failed, so there is no reliability signal.",
            detail: "Only skipped, cancelled or neutral runs were returned.",
            signals: { "runs_reviewed" => runs.size }
          )
        end

        successes = decisive.count(&:successful?)
        failures = decisive.count(&:failed?)
        success_rate = successes.to_f / decisive.size
        latest = decisive.max_by { |run| run.run_started_at || run.updated_at }
        latest_days = latest&.run_started_at ? days_since(latest.run_started_at) : nil

        rate_points = (70 * success_rate).round
        recency_points =
          if latest_days.nil? then 0
          elsif latest_days <= 7 then 15
          elsif latest_days <= 30 then 10
          elsif latest_days <= 90 then 4
          else 0
          end
        breadth_points = 15
        score = rate_points + recency_points + breadth_points

        failed_example = decisive.select(&:failed?).max_by { |run| run.run_started_at || run.updated_at }
        evidence = [
          evidence(
            label: "Completed run outcomes",
            detail: "#{successes} succeeded and #{failures} failed across #{decisive.size} decisive run(s).",
            status: success_rate >= 0.8 ? "supports" : (success_rate < 0.6 ? "concerns" : "info")
          ),
          evidence(
            label: "Success rate",
            detail: "#{(success_rate * 100).round(1)}% of decisive runs succeeded.",
            source: "forgeboard",
            status: success_rate >= 0.8 ? "supports" : (success_rate < 0.6 ? "concerns" : "info")
          ),
          evidence(
            label: "Most recent run",
            detail: latest ? "#{latest.conclusion.presence || latest.status} #{latest_days ? relative_time(latest.run_started_at) : "at an unknown time"} (#{latest.name.presence || "workflow"})." : "No recent run timestamp was available.",
            status: latest&.successful? ? "supports" : "concerns"
          ),
          evidence(
            label: "Workflow coverage",
            detail: "#{configured} workflow definition(s) found; #{workflows["test_commands"].to_a.size > 0 ? "test commands were detected" : "no test command was detected"} in workflow files.",
            source: "forgeboard",
            status: configured.positive? ? "supports" : "info"
          )
        ]

        if failed_example
          evidence << evidence(
            label: "Recent failure",
            detail: "#{failed_example.name.presence || "Workflow"} concluded #{failed_example.conclusion}.",
            status: "concerns"
          )
        end

        summary = "#{(success_rate * 100).round(1)}% of #{decisive.size} decisive runs succeeded; the latest run #{latest&.successful? ? "succeeded" : "did not succeed"}."
        availability = snapshot.available?("workflows") ? "available" : "partial"

        result(
          score: score,
          summary: summary,
          evidence: evidence,
          signals: {
            "runs_reviewed" => runs.size,
            "decisive_runs" => decisive.size,
            "successful_runs" => successes,
            "failed_runs" => failures,
            "success_rate" => (success_rate * 100).round(1),
            "workflows_configured" => configured,
            "latest_run_at" => latest&.run_started_at&.utc&.iso8601,
            "latest_conclusion" => latest&.conclusion
          },
          availability: availability
        )
      end
    end
  end
end
