module Health
  module Categories
    class Maintenance < Health::Category
      KEY = "maintenance"

      def call
        latest_commit = repository.latest_commit
        latest_at = latest_commit&.committed_at || parse_time(counts["latest_commit_at"])

        if latest_at.nil?
          return unavailable_result(
            summary: "No commit history was returned by GitHub, so maintenance activity cannot be measured.",
            detail: "GitHub returned no commits for the default branch.",
            signals: { "commits_reviewed" => 0 }
          )
        end

        commit_days = days_since(latest_at)
        recency_points =
          if commit_days <= 14 then 50
          elsif commit_days <= 30 then 45
          elsif commit_days <= 90 then 35
          elsif commit_days <= 180 then 25
          elsif commit_days <= 365 then 12
          else 0
          end

        commits_90 = counts["commits_last_90_days"].to_i
        activity_points =
          if commits_90 >= 30 then 30
          elsif commits_90 >= 15 then 26
          elsif commits_90 >= 5 then 18
          elsif commits_90 >= 1 then 10
          else 0
          end

        pushed_at = parse_time(payload.dig("repository", "pushed_at"))
        push_days = days_since(pushed_at)
        push_points =
          if push_days.nil? then 0
          elsif push_days <= 30 then 20
          elsif push_days <= 90 then 12
          elsif push_days <= 180 then 5
          else 0
          end

        archived = payload.dig("repository", "archived") == true
        score = recency_points + activity_points + push_points
        score = [ score - 20, 40 ].min if archived

        evidence = [
          evidence(
            label: "Latest commit",
            detail: "#{latest_commit&.short_sha || counts["head_sha"].to_s.first(7)} — #{latest_commit&.summary_line || "commit metadata"}; committed #{relative_time(latest_at)}.",
            status: commit_days <= 90 ? "supports" : "concerns"
          ),
          evidence(
            label: "Commit cadence",
            detail: "#{commits_90} commits in the last 90 days (from the most recent 40 commits returned by GitHub).",
            source: "forgeboard",
            status: commits_90 >= 5 ? "supports" : "concerns"
          ),
          evidence(
            label: "Last push",
            detail: pushed_at ? "Any branch was last pushed #{relative_time(pushed_at)}." : "GitHub did not report a push timestamp.",
            status: push_days && push_days <= 90 ? "supports" : "concerns"
          ),
          evidence(
            label: "Open work",
            detail: "#{counts["open_issues"]} open issue(s) and #{counts["open_pull_requests"]} open pull request(s)#{counts["counts_approximate"] ? " (approximate counts)" : ""}.",
            status: "info"
          )
        ]

        if archived
          evidence << evidence(
            label: "Archived",
            detail: "GitHub marks this repository as archived; no new work is expected.",
            status: "concerns"
          )
        end

        summary = "Last commit #{relative_time(latest_at)}; #{commits_90} commits in the last 90 days."
        summary += " The repository is archived, which caps this category." if archived

        result(
          score: score,
          summary: summary,
          evidence: evidence,
          signals: {
            "days_since_commit" => commit_days,
            "commits_last_90_days" => commits_90,
            "days_since_push" => push_days,
            "archived" => archived,
            "recency_points" => recency_points,
            "activity_points" => activity_points,
            "push_points" => push_points,
            "open_issues" => counts["open_issues"],
            "open_pull_requests" => counts["open_pull_requests"]
          }
        )
      end
    end
  end
end
