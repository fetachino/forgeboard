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
        review = payload.fetch("security_review", {})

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
          ),
          public_advisory_evidence(review)
        ].compact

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
            "security_alerts_enabled" => security_enabled,
            "security_review_status" => review["status"],
            "security_review_score" => review["score"],
            "security_review_vulnerabilities" => Array(review["vulnerabilities"]).size
          }
        )
      end

      private

        def public_advisory_evidence(review)
          return nil if review.blank?

          counts = review["severity_counts"] || {}
          high = counts["critical"].to_i + counts["high"].to_i
          detail = if review["osv_errors"].present? && Array(review["vulnerabilities"]).empty?
            "Public OSV lookup was unavailable, so this is not evidence of a clean dependency set."
          elsif review["packages_scanned"].to_i.zero?
            "No supported lockfile with pinned versions was available for public advisory scanning."
          elsif high.positive?
            "#{high} critical or high severity public advisory match(es) across #{review["packages_scanned"].to_i} packages."
          elsif Array(review["vulnerabilities"]).any?
            "#{Array(review["vulnerabilities"]).size} public advisory match(es) across #{review["packages_scanned"].to_i} packages."
          else
            "No public OSV advisories matched #{review["packages_scanned"].to_i} packages from #{Array(review["parsed_files"]).size} lockfile(s)."
          end

          status = if review["status"] == "attention"
            "concerns"
          elsif review["osv_errors"].present? || review["packages_scanned"].to_i.zero?
            "unavailable"
          else
            "supports"
          end

          evidence(
            label: "Public advisory scan",
            detail: detail,
            source: "forgeboard",
            status: status
          )
        end
    end
  end
end
