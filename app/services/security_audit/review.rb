module SecurityAudit
  # Produces a reproducible security review from public inputs: parsed
  # lockfiles, OSV advisories, community policy files and GitHub Actions
  # configuration. It deliberately does not pretend to be a code audit.
  class Review
    SEVERITY_WEIGHT = { "critical" => 25, "high" => 15, "medium" => 5, "low" => 2, "unknown" => 1 }.freeze

    def initialize(tree:, file_texts:, repository: nil, workflows: [], vulnerability_alerts: nil, osv_client: nil)
      @repository = repository
      @tree = tree || {}
      @file_texts = file_texts || {}
      @workflows = Array(workflows)
      @vulnerability_alerts = vulnerability_alerts
      @osv_client = osv_client || OsvClient.new
    end

    def call
      scan = DependencyScanner.new(file_texts: @file_texts).call
      advisories = if scan.packages.empty?
        OsvClient::Result.new(vulnerabilities: [], queried: 0, errors: [], cached: false)
      else
        @osv_client.query(scan.packages)
      end
      workflow = workflow_review
      checks = build_checks(scan, advisories, workflow)
      score = score_for(scan, advisories, workflow, checks)
      severity_counts = count_severities(advisories.vulnerabilities)

      {
        "version" => "1.0.0",
        "checked_at" => Time.current.utc.iso8601,
        "status" => status_for(advisories, severity_counts, checks),
        "score" => score,
        "grade" => grade_for(score),
        "summary" => summary_for(advisories, severity_counts),
        "packages_scanned" => scan.packages.size,
        "parsed_files" => scan.parsed_files,
        "skipped_files" => scan.skipped_files,
        "vulnerabilities" => advisories.vulnerabilities.map { |vulnerability| present_vulnerability(vulnerability) },
        "severity_counts" => severity_counts,
        "workflow" => workflow,
        "checks" => checks,
        "vulnerability_alerts" => {
          "visible" => !@vulnerability_alerts.nil?,
          "enabled" => @vulnerability_alerts,
          "supplemental" => true,
          "note" => "GitHub alert visibility is reported as context only; the OSV scan above would still run and score without a token."
        },
        "osv_errors" => advisories.errors,
        "scope" => "Lockfile advisories, security policy, update automation and GitHub Actions permission/pinning review for the default branch."
      }
    end

    private

      def present_vulnerability(vulnerability)
        {
          "id" => vulnerability["id"],
          "aliases" => Array(vulnerability["aliases"]),
          "summary" => vulnerability["summary"].presence || "Known vulnerability #{vulnerability["id"]}.",
          "severity" => vulnerability["severity"].to_s.presence || "unknown",
          "package" => vulnerability["package"],
          "ecosystem" => vulnerability["ecosystem"],
          "version" => vulnerability["version"],
          "manifest" => vulnerability["manifest"],
          "url" => vulnerability["url"]
        }
      end

      def build_checks(scan, advisories, workflow)
        alerts = @vulnerability_alerts
        [
          {
            "key" => "dependency_advisories",
            "label" => "Known dependency advisories",
            "status" => advisory_status(advisories, scan),
            "detail" => advisory_detail(advisories, scan),
            "provenance" => "forgeboard"
          },
          {
            "key" => "security_policy",
            "label" => "Security reporting policy",
            "status" => security_policy_path ? "passed" : "warning",
            "detail" => security_policy_path ? "Found #{security_policy_path}." : "No SECURITY.md was found in the default branch.",
            "provenance" => "github"
          },
          {
            "key" => "dependency_automation",
            "label" => "Dependency update automation",
            "status" => (@tree["dependabot"].present? || @tree["renovate"].present?) ? "passed" : "warning",
            "detail" => dependency_automation_detail,
            "provenance" => "github"
          },
          {
            "key" => "workflow_hardening",
            "label" => "GitHub Actions hardening",
            "status" => workflow["status"],
            "detail" => workflow["detail"],
            "provenance" => "github"
          },
          {
            "key" => "github_alerts",
            "label" => "GitHub vulnerability alerts",
            "status" => alerts.nil? ? "unavailable" : (alerts ? "passed" : "warning"),
            "detail" => alerts.nil? ? "The connected token cannot see GitHub alert settings; the public OSV scan above does not depend on it." :
              (alerts ? "GitHub vulnerability alerts are enabled." : "GitHub vulnerability alerts are disabled for this repository."),
            "provenance" => "github",
            "weight" => 0,
            "role" => "supplemental"
          }
        ]
      end

      def advisory_status(advisories, scan)
        return "unavailable" if scan.packages.empty?
        return "unavailable" if advisories.errors.any? && advisories.vulnerabilities.empty?
        return "failed" if count_severities(advisories.vulnerabilities).slice("critical", "high").values.sum.positive?

        advisories.vulnerabilities.any? ? "warning" : "passed"
      end

      def advisory_detail(advisories, scan)
        return "No supported lockfile with pinned versions was found." if scan.packages.empty?
        return "OSV lookup failed: #{advisories.errors.first}" if advisories.errors.any? && advisories.vulnerabilities.empty?

        if advisories.vulnerabilities.empty?
          "No OSV advisories matched #{scan.packages.size} packages from #{scan.parsed_files.size} lockfile(s)."
        else
          "#{advisories.vulnerabilities.size} advisory match(es) across #{scan.packages.size} packages; see the findings below."
        end
      end

      def dependency_automation_detail
        tools = []
        tools << "Dependabot" if @tree["dependabot"].present?
        tools << "Renovate" if @tree["renovate"].present?
        tools.any? ? "#{tools.to_sentence} configuration found." : "No Dependabot or Renovate configuration was found."
      end

      def workflow_review
        return empty_workflow_review if @workflows.empty?

        findings = []
        broad_permissions = []
        missing_permissions = []
        pull_request_target = []
        unpinned = 0

        @workflows.each do |file|
          content = file["content"].to_s
          path = file["path"].to_s
          next if content.blank?

          if content.match?(/^\s*permissions:\s*write-all/m)
            broad_permissions << path
          elsif !content.match?(/^\s*permissions:/m)
            missing_permissions << path
          end
          pull_request_target << path if content.match?(/pull_request_target/)
          content.scan(/^\s*(?:-\s*)?uses:\s*([^\s#]+)/).flatten.each do |action|
            next if action.start_with?("./", "docker://")

            unpinned += 1 unless action.match?(/@[0-9a-f]{40}\z/i)
          end
        end

        if broad_permissions.any?
          findings << finding("high", "workflow", "Workflow permissions grant write-all", broad_permissions.to_sentence)
        elsif missing_permissions.any?
          findings << finding("medium", "workflow", "Workflows rely on default token permissions", missing_permissions.to_sentence)
        end
        if pull_request_target.any?
          findings << finding("high", "workflow", "pull_request_target is used", "Review checkout and secret exposure in #{pull_request_target.to_sentence}.")
        end
        if unpinned.positive?
          findings << finding("medium", "workflow", "Actions are not pinned to commit SHAs", "#{unpinned} action reference(s) use a tag or branch.")
        end

        {
          "files_reviewed" => @workflows.size,
          "findings" => findings,
          "broad_permissions" => broad_permissions,
          "missing_permissions" => missing_permissions,
          "pull_request_target" => pull_request_target,
          "unpinned_actions" => unpinned,
          "status" => findings.any? { |item| item["severity"] == "high" } ? "failed" : (findings.any? ? "warning" : "passed"),
          "detail" => (
            if findings.empty?
              "Reviewed #{@workflows.size} workflow file(s); no broad default permissions, pull_request_target or tag-pinned actions were found."
            else
              "#{findings.size} workflow hardening finding(s) across #{@workflows.size} file(s)."
            end
          )
        }
      end

      def empty_workflow_review
        {
          "files_reviewed" => 0,
          "findings" => [],
          "broad_permissions" => [],
          "missing_permissions" => [],
          "pull_request_target" => [],
          "unpinned_actions" => 0,
          "status" => "unavailable",
          "detail" => "No GitHub Actions workflow files were available to review."
        }
      end

      def finding(severity, category, title, detail)
        { "severity" => severity, "category" => category, "title" => title, "detail" => detail }
      end

      def security_policy_path
        @tree.dig("community", "security").presence
      end

      def count_severities(vulnerabilities)
        counts = Hash.new(0)
        vulnerabilities.each { |vulnerability| counts[normalize_severity(vulnerability["severity"])] += 1 }
        counts
      end

      def normalize_severity(value)
        label = value.to_s.downcase
        return "critical" if label.include?("critical")
        return "high" if label.include?("high")
        return "medium" if label.include?("moderate") || label.include?("medium")
        return "low" if label.include?("low")

        "unknown"
      end

      def score_for(scan, advisories, workflow, checks)
        return nil if scan.packages.empty?
        return nil if advisories.errors.any? && advisories.vulnerabilities.empty?

        score = 100
        severity_counts = count_severities(advisories.vulnerabilities)
        score -= (severity_counts["critical"] * SEVERITY_WEIGHT["critical"])
        score -= (severity_counts["high"] * SEVERITY_WEIGHT["high"])
        score -= [ severity_counts["medium"] * SEVERITY_WEIGHT["medium"], 20 ].min
        score -= [ (severity_counts["low"] + severity_counts["unknown"]) * SEVERITY_WEIGHT["low"], 10 ].min
        score -= 8 unless security_policy_path
        score -= 7 unless @tree["dependabot"].present? || @tree["renovate"].present?
        score -= 15 if workflow["status"] == "failed"
        score -= 5 if workflow["status"] == "warning"
        score -= 5 if checks.find { |check| check["key"] == "dependency_advisories" }["status"] == "unavailable"
        [ score, 0 ].max
      end

      def grade_for(score)
        return "—" if score.nil?

        case score
        when 90.. then "A"
        when 80...90 then "B"
        when 70...80 then "C"
        when 60...70 then "D"
        else "F"
        end
      end

      def status_for(advisories, severity_counts, checks)
        return "attention" if severity_counts.slice("critical", "high").values.sum.positive?
        return "attention" if checks.any? { |check| check["status"] == "failed" }
        return "partial" if advisories.errors.any? || checks.any? { |check| check["status"] == "unavailable" }

        "reviewed"
      end

      def summary_for(advisories, severity_counts)
        return "Public advisory lookup was unavailable; GitHub alert visibility is reported separately." if advisories.errors.any? && advisories.vulnerabilities.empty?
        return "No known advisories matched the parsed lockfiles." if advisories.vulnerabilities.empty?

        "#{advisories.vulnerabilities.size} advisory match(es): " +
          severity_counts.map { |severity, count| "#{count} #{severity}" }.join(", ") + "."
      end
  end
end
