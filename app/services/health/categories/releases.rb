module Health
  module Categories
    class Releases < Health::Category
      KEY = "releases"

      def call
        unless snapshot.available?("releases")
          return unavailable_result(
            summary: "GitHub release data was unavailable, so release consistency cannot be measured.",
            detail: "The releases endpoint did not return data.",
            signals: {}
          )
        end

        published = repository.releases.published.recent.limit(30).to_a
        latest = published.select(&:published_at).max_by(&:published_at)
        twelve_month_count = counts["releases_last_12_months"].to_i

        if published.empty?
          return result(
            score: 0,
            summary: "No published GitHub releases were found.",
            signals: { "releases_last_12_months" => 0, "total_releases" => 0 },
            evidence: [
              evidence(
                label: "Published releases",
                detail: "GitHub returned no published releases for this repository.",
                status: "concerns"
              )
            ]
          )
        end

        latest_days = latest ? days_since(latest.published_at) : nil
        recency_points =
          if latest_days.nil? then 0
          elsif latest_days <= 90 then 40
          elsif latest_days <= 180 then 30
          elsif latest_days <= 365 then 20
          elsif latest_days <= 730 then 8
          else 0
          end
        cadence_points =
          if twelve_month_count >= 12 then 40
          elsif twelve_month_count >= 6 then 32
          elsif twelve_month_count >= 3 then 22
          elsif twelve_month_count >= 1 then 12
          else 0
          end
        semver_points = if latest&.semver? then 20 elsif latest then 10 else 0 end
        score = recency_points + cadence_points + semver_points

        evidence = [
          evidence(
            label: "Latest release",
            detail: latest ? "#{latest.tag_name} published #{relative_time(latest.published_at)}." : "No release has a published timestamp.",
            status: latest_days ? (latest_days <= 365 ? "supports" : "concerns") : "info"
          ),
          evidence(
            label: "Release cadence",
            detail: "#{twelve_month_count} published release(s) in the last 12 months (from the most recent 20 returned by GitHub).",
            source: "forgeboard",
            status: twelve_month_count >= 3 ? "supports" : "concerns"
          ),
          evidence(
            label: "Tag format",
            detail: latest&.semver? ? "#{latest.tag_name} follows a semantic version pattern." : "#{latest&.tag_name || "The latest tag"} does not follow a v?major.minor.patch pattern.",
            source: "forgeboard",
            status: latest&.semver? ? "supports" : "concerns"
          )
        ]

        if latest&.prerelease
          evidence << evidence(
            label: "Prerelease",
            detail: "The latest release is marked as a prerelease.",
            status: "info"
          )
        end

        result(
          score: score,
          summary: latest ? "Latest release #{latest.tag_name}, #{relative_time(latest.published_at)}; #{twelve_month_count} release(s) in 12 months." : "#{twelve_month_count} release(s) in the last 12 months.",
          evidence: evidence,
          signals: {
            "latest_tag" => latest&.tag_name,
            "days_since_release" => latest_days,
            "releases_last_12_months" => twelve_month_count,
            "total_releases" => published.size,
            "semver" => latest&.semver?,
            "prerelease" => latest&.prerelease?,
            "recency_points" => recency_points,
            "cadence_points" => cadence_points
          }
        )
      end
    end
  end
end
