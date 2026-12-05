module Health
  module Categories
    class Dependencies < Health::Category
      KEY = "dependencies"

      def call
        dependencies = payload.fetch("dependencies", {})
        manifests = Array(dependencies["manifests"])
        lockfiles = Array(dependencies["lockfiles"])
        dependabot = dependencies["dependabot_config"]
        renovate = dependencies["renovate_config"]
        security = dependencies.fetch("security_alerts", {})
        security_available = security["available"] == true
        security_enabled = security["enabled"] == true

        if dependencies.empty? || (manifests.empty? && lockfiles.empty? && dependabot.nil? && renovate.nil?)
          return unavailable_result(
            summary: "No dependency manifest, lockfile or dependency automation was found.",
            detail: "Dependency maintenance cannot be measured without dependency files.",
            signals: { "manifests" => manifests, "lockfiles" => lockfiles }
          )
        end

        score = 0
        score += 20 if manifests.any?
        score += 25 if lockfiles.any?
        score += 30 if dependabot
        score += 15 if renovate
        score += 10 if security_available && security_enabled

        evidence = [
          evidence(
            label: "Dependency manifest",
            detail: manifests.any? ? "Found: #{manifests.first(5).join(", ")}#{manifests.size > 5 ? " (+#{manifests.size - 5} more)" : ""}." : "No dependency manifest was found.",
            status: manifests.any? ? "supports" : "concerns"
          ),
          evidence(
            label: "Lockfile",
            detail: lockfiles.any? ? "Resolved versions are pinned in #{lockfiles.first(5).join(", ")}." : "No lockfile was found; resolved versions are not pinned.",
            source: "forgeboard",
            status: lockfiles.any? ? "supports" : "concerns"
          ),
          evidence(
            label: "Update automation",
            detail: [ dependabot ? "Dependabot (#{dependabot})" : nil, renovate ? "Renovate (#{renovate})" : nil ].compact.presence&.join(" and ")&.then { |items| "#{items} configured." } || "No Dependabot or Renovate configuration was found.",
            status: dependabot || renovate ? "supports" : "concerns"
          ),
          evidence(
            label: "Vulnerability alerts",
            detail: if !security_available
              "GitHub did not expose vulnerability alert settings to this token. This is reported as unavailable, not as disabled."
                    elsif security_enabled
              "GitHub vulnerability alerts are enabled."
                    else
              "GitHub vulnerability alerts are disabled."
                    end,
            source: security_available ? "github" : "forgeboard",
            status: security_available ? (security_enabled ? "supports" : "concerns") : "info"
          )
        ]

        summary = [
          manifests.any? ? "manifest present" : "no manifest",
          lockfiles.any? ? "lockfile present" : "no lockfile",
          dependabot || renovate ? "update automation configured" : "no update automation"
        ].join("; ") + "."

        result(
          score: score,
          summary: summary,
          evidence: evidence,
          availability: lockfiles.any? ? "available" : "partial",
          signals: {
            "manifests" => manifests,
            "lockfiles" => lockfiles,
            "dependabot" => dependabot,
            "renovate" => renovate,
            "security_alerts_available" => security_available,
            "security_alerts_enabled" => security_enabled
          }
        )
      end
    end
  end
end
