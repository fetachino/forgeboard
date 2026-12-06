module Repositories
  # Fetches a repository's GitHub evidence, stores a point-in-time snapshot and
  # refreshes the normalized rows used by the UI. Health scoring is deliberately
  # separate: it only reads what was captured here.
  class Synchronizer
    MAX_README_BYTES = 120_000
    MAX_WORKFLOW_FILES = 8
    Result = Struct.new(:repository, :snapshot, :warnings, keyword_init: true)

    def initialize(repository, client: nil, now: Time.current)
      @repository = repository
      @client = client || Github::Client.new(token: repository.github_token)
      @now = now
      @warnings = []
      @availability = {
        "repository" => true,
        "commits" => true,
        "releases" => true,
        "pull_requests" => true,
        "workflow_runs" => true,
        "workflows" => true,
        "tree" => true,
        "readme" => false,
        "security_alerts" => false,
        "issues_search" => true
      }
    end

    def call
      @repository.update!(sync_status: "running", sync_started_at: @now, sync_error: nil)
      data = fetch_remote

      snapshot = nil
      Repository.transaction do
        apply_repository_attributes(data)
        snapshot = persist_snapshot(data)
        persist_commits(data)
        persist_releases(data)
        persist_pull_requests(data)
        persist_workflow_runs(data)
        record_metrics(snapshot, data)
      end

      @repository.update!(sync_status: "completed", sync_error: nil, synced_at: Time.current)
      Result.new(repository: @repository, snapshot: snapshot, warnings: @warnings)
    rescue Github::Client::Error, ActiveRecord::RecordInvalid => error
      @repository.update_columns(
        sync_status: "failed",
        sync_error: readable_error(error).truncate(1_000),
        updated_at: Time.current
      ) if @repository.persisted?
      raise
    end

    private

      def fetch_remote
        repo = @client.repository(@repository.full_name)
        raise Github::Client::NotFound.new("GitHub did not return a repository.") if repo.blank?

        branch = repo["default_branch"].presence || "main"

        pagination = {}
        commits_page = optional("commits") do
          @client.commits_page(@repository.full_name, sha: branch, max_pages: 2)
        end
        pagination["commits"] = commits_page&.metadata
        commits = commits_page&.items || []

        releases_page = optional("releases") do
          @client.releases_page(@repository.full_name, max_pages: 2)
        end
        pagination["releases"] = releases_page&.metadata
        releases = releases_page&.items || []

        pull_requests_page = optional("pull_requests") do
          @client.pull_requests_page(@repository.full_name, state: "open", max_pages: 2)
        end
        pagination["pull_requests"] = pull_requests_page&.metadata
        pull_requests = pull_requests_page&.items || []

        workflow_runs_page = optional("workflow_runs") do
          @client.workflow_runs_page(@repository.full_name, max_pages: 2)
        end
        pagination["workflow_runs"] = workflow_runs_page&.metadata
        workflow_runs = workflow_runs_page&.items || []

        workflows_page = optional("workflows") do
          @client.workflows_page(@repository.full_name, max_pages: 1)
        end
        pagination["workflows"] = workflows_page&.metadata
        workflows = workflows_page&.items || []
        tree = optional("tree") { @client.tree(@repository.full_name, ref: branch) }
        tree_entries = tree.is_a?(Hash) ? Array(tree["entries"]) : []
        tree_truncated = tree.is_a?(Hash) ? tree["truncated"] == true : true
        tree_signals = TreeSignals.new(entries: tree_entries, truncated: tree_truncated).call

        readme_path = tree_signals.dig("community", "readme")
        readme_content = readme_path ? fetch_file(readme_path) : nil
        @availability["readme"] = readme_content.present?

        workflow_files = Array(tree_signals["workflow_paths"]).first(MAX_WORKFLOW_FILES).filter_map do |path|
          content = fetch_file(path)
          { "path" => path, "content" => content } if content.present?
        end

        documentation = Documentation::Analyzer.new(
          readme: { "path" => readme_path, "content" => readme_content.to_s },
          tree: tree_signals
        ).call

        workflows_data = Workflows::Analyzer.new(files: workflow_files).call
        workflows_data["available"] = @availability.fetch("workflows", true) || workflow_files.any?

        testing = Testing::Evidence.new(
          tree: tree_signals,
          workflows: workflows_data,
          documentation: documentation
        ).call

        security_alerts = fetch_security_alerts
        @availability["security_alerts"] = !security_alerts.nil?
        dependencies = Dependencies::Evidence.new(
          tree: tree_signals,
          security_alerts: security_alerts
        ).call

        lockfile_texts = Array(tree_signals["lockfiles"]).first(8).to_h do |path|
          [ path, fetch_file(path, limit: 250_000) ]
        end.compact
        security_review = SecurityAudit::Review.new(
          repository: @repository,
          tree: tree_signals,
          file_texts: lockfile_texts,
          workflows: workflow_files,
          vulnerability_alerts: security_alerts
        ).call

        open_issues = search_count("issue")
        open_pull_requests = search_count("pr")
        issues_search_ok = !open_issues.nil?
        counts_approximate = false

        if open_pull_requests.nil? && @availability.fetch("pull_requests", true)
          open_pull_requests = pull_requests.size
          counts_approximate = true
        end

        if open_issues.nil?
          open_issues = [ repo["open_issues_count"].to_i - open_pull_requests.to_i, 0 ].max
          counts_approximate = true
        end
        @availability["issues_search"] = issues_search_ok

        parsed_commits = commits.filter_map { |commit| parse_commit(commit) }
        parsed_releases = releases.filter_map { |release| parse_release(release) }
                                       .reject { |release| release[:draft] }
        parsed_runs = workflow_runs.filter_map { |run| parse_workflow_run(run) }
        parsed_pulls = pull_requests.filter_map { |pull| parse_pull_request(pull) }

        completed_runs = parsed_runs.select { |run| run["status"] == "completed" }
        successful_runs = completed_runs.count { |run| run["conclusion"] == "success" }
        failed_runs = completed_runs.count do |run|
          %w[failure timed_out startup_failure action_required].include?(run["conclusion"])
        end
        decisive_runs = successful_runs + failed_runs
        success_rate = decisive_runs.positive? ? (successful_runs.to_f / decisive_runs * 100).round(1) : nil

        counts = {
          "open_issues" => open_issues,
          "open_pull_requests" => open_pull_requests,
          "counts_approximate" => counts_approximate,
          "commits_reviewed" => parsed_commits.size,
          "commits_last_30_days" => parsed_commits.count { |commit| commit[:committed_at] >= 30.days.ago(@now) },
          "commits_last_90_days" => parsed_commits.count { |commit| commit[:committed_at] >= 90.days.ago(@now) },
          "releases_reviewed" => parsed_releases.size,
          "releases_last_12_months" => parsed_releases.count do |release|
            release[:published_at].present? && release[:published_at] >= 12.months.ago(@now)
          end,
          "total_releases" => parsed_releases.size,
          "workflow_runs_reviewed" => parsed_runs.size,
          "completed_workflow_runs" => completed_runs.size,
          "ci_successful_runs" => successful_runs,
          "ci_failed_runs" => failed_runs,
          "ci_success_rate" => success_rate,
          "head_sha" => parsed_commits.first&.dig(:sha),
          "latest_commit_at" => parsed_commits.first&.dig(:committed_at)&.utc&.iso8601,
          "latest_release_at" => parsed_releases.map { |release| release[:published_at] }.compact.max&.utc&.iso8601,
          "latest_release_tag" => parsed_releases.max_by { |release| release[:published_at] || Time.at(0) }&.dig(:tag_name),
          "latest_workflow_conclusion" => parsed_runs.find { |run| run["status"] == "completed" }&.dig("conclusion")
        }

        Github::RateLimitBudget.observe(@client.rate_limit)

        payload = {
          "fetched_at" => @now.utc.iso8601,
          "api_version" => "2022-11-28",
          "repository" => repository_payload(repo),
          "counts" => counts,
          "tree" => tree_signals,
          "documentation" => documentation,
          "testing" => testing,
          "workflows" => workflows_data,
          "dependencies" => dependencies,
          "security_review" => security_review,
          "availability" => @availability,
          "pagination" => pagination,
          "rate_limit" => (@client.rate_limit || {}).merge("budget" => Github::RateLimitBudget.status),
          "warnings" => @warnings
        }

        {
          repo: repo,
          branch: branch,
          snapshot: payload,
          pagination: pagination,
          commits: parsed_commits,
          releases: parsed_releases,
          pull_requests: parsed_pulls,
          workflow_runs: parsed_runs,
          counts: counts,
          availability: @availability,
          tree: tree_signals,
          documentation: documentation,
          testing: testing,
          workflows: workflows_data,
          dependencies: dependencies,
          security_review: security_review
        }
      end

      def optional(section)
        yield
      rescue Github::Client::RateLimited
        raise
      rescue Github::Client::NetworkError, Github::Client::ServerError
        raise
      rescue Github::Client::Error => error
        @availability[section] = false
        @warnings << "#{section.tr("_", " ").capitalize} unavailable: #{error.message}"
        nil
      end

      def fetch_file(path, limit: MAX_README_BYTES)
        content = @client.file_text(@repository.full_name, path)
        return content if content.nil? || content.bytesize <= limit

        @warnings << "#{path} was truncated to #{limit} bytes for analysis."
        content.byteslice(0, limit)
      rescue Github::Client::Forbidden => error
        @warnings << "Could not read #{path}: #{error.message}"
        nil
      end

      def fetch_security_alerts
        return nil unless @client.authenticated?

        @client.vulnerability_alerts_enabled(@repository.full_name)
      rescue Github::Client::Error => error
        @warnings << "Vulnerability alert settings unavailable: #{error.message}"
        nil
      end

      def search_count(type)
        @client.search_issue_count(@repository.full_name, type: type)
      rescue Github::Client::Error => error
        @warnings << "GitHub search count for #{type} unavailable: #{error.message}"
        nil
      end

      def parse_commit(commit)
        data = commit["commit"] || {}
        author = data["author"] || data["committer"] || {}
        committed_at = parse_time(author["date"])
        return nil if commit["sha"].blank? || committed_at.nil?

        {
          sha: commit["sha"],
          message: data["message"].to_s,
          author_name: author["name"],
          author_login: commit.dig("author", "login"),
          committed_at: committed_at,
          html_url: commit["html_url"]
        }
      end

      def parse_release(release)
        return nil if release["tag_name"].blank?

        {
          tag_name: release["tag_name"],
          name: release["name"],
          published_at: parse_time(release["published_at"]) || parse_time(release["created_at"]),
          html_url: release["html_url"],
          prerelease: release["prerelease"] == true,
          draft: release["draft"] == true
        }
      end

      def parse_pull_request(pull)
        return nil if pull["number"].blank?

        {
          number: pull["number"],
          title: pull["title"],
          state: pull["state"].presence || "open",
          merged_at: parse_time(pull["merged_at"]),
          author_login: pull.dig("user", "login"),
          html_url: pull["html_url"],
          draft: pull["draft"] == true,
          github_created_at: parse_time(pull["created_at"]),
          github_updated_at: parse_time(pull["updated_at"])
        }
      end

      def parse_workflow_run(run)
        return nil if run["id"].blank?

        {
          "github_run_id" => run["id"],
          "name" => run["name"],
          "workflow_name" => run["name"],
          "status" => run["status"],
          "conclusion" => run["conclusion"],
          "branch" => run["head_branch"],
          "event" => run["event"],
          "run_started_at" => parse_time(run["run_started_at"] || run["created_at"]),
          "html_url" => run["html_url"]
        }
      end

      def apply_repository_attributes(data)
        repo = data[:repo]
        @repository.assign_attributes(
          github_id: repo["id"],
          full_name: repo["full_name"].presence || @repository.full_name,
          name: repo["name"].presence || @repository.name,
          owner_login: repo.dig("owner", "login").presence || @repository.owner_login,
          description: repo["description"],
          default_branch: repo["default_branch"],
          private: repo["private"] == true,
          archived: repo["archived"] == true,
          fork: repo["fork"] == true,
          html_url: repo["html_url"],
          homepage: repo["homepage"].presence,
          language: repo["language"],
          license_key: repo.dig("license", "spdx_id"),
          license_name: repo.dig("license", "name"),
          topics: Array(repo["topics"]),
          stargazers_count: repo["stargazers_count"].to_i,
          forks_count: repo["forks_count"].to_i,
          watchers_count: repo["watchers_count"].to_i,
          open_issues_count: repo["open_issues_count"].to_i,
          size_kb: repo["size"],
          pushed_at: parse_time(repo["pushed_at"]),
          github_created_at: parse_time(repo["created_at"])
        )
        @repository.save!
      end

      def persist_snapshot(data)
        @repository.snapshots.create!(
          captured_at: @now,
          commit_sha: data[:counts]["head_sha"],
          payload: data[:snapshot],
          availability: data[:availability],
          source: "github_api"
        )
      end

      def persist_commits(data)
        rows = data[:commits].map do |commit|
          commit.merge(repository_id: @repository.id, created_at: Time.current, updated_at: Time.current)
        end
        RepositoryCommit.upsert_all(rows, unique_by: %i[repository_id sha]) if rows.any?
      end

      def persist_releases(data)
        rows = data[:releases].map do |release|
          release.merge(repository_id: @repository.id, created_at: Time.current, updated_at: Time.current)
        end
        Release.upsert_all(rows, unique_by: %i[repository_id tag_name]) if rows.any?
      end

      def persist_pull_requests(data)
        rows = data[:pull_requests].map do |pull|
          pull.merge(repository_id: @repository.id, created_at: Time.current, updated_at: Time.current)
        end
        return if rows.empty?

        PullRequest.upsert_all(rows, unique_by: %i[repository_id number])
      end

      def persist_workflow_runs(data)
        rows = data[:workflow_runs].map do |run|
          run.symbolize_keys.merge(repository_id: @repository.id, created_at: Time.current, updated_at: Time.current)
        end
        WorkflowRun.upsert_all(rows, unique_by: %i[repository_id github_run_id]) if rows.any?
      end

      def record_metrics(snapshot, data)
        counts = data[:counts]
        timestamp = @now
        metrics = [
          [ "stargazers", @repository.stargazers_count, "stars", "github" ],
          [ "forks", @repository.forks_count, "forks", "github" ],
          [ "open_issues", counts["open_issues"], "issues", "github" ],
          [ "open_pull_requests", counts["open_pull_requests"], "pull requests", "github" ],
          [ "commits_last_30_days", counts["commits_last_30_days"], "commits", "forgeboard" ],
          [ "commits_last_90_days", counts["commits_last_90_days"], "commits", "forgeboard" ],
          [ "releases_last_12_months", counts["releases_last_12_months"], "releases", "forgeboard" ],
          [ "ci_success_rate", counts["ci_success_rate"], "%", "forgeboard" ],
          [ "test_file_count", data[:tree]["test_file_count"], "files", "forgeboard" ],
          [ "documentation_file_count", data[:tree]["docs_file_count"], "files", "forgeboard" ]
        ]

        metrics.each do |name, value, unit, source|
          next if value.nil?

          snapshot.metrics.create!(
            repository: @repository,
            name: name,
            value: value,
            unit: unit,
            source: source,
            observed_at: timestamp,
            metadata: {}
          )
        end
      end

      def repository_payload(repo)
        {
          "full_name" => repo["full_name"],
          "description" => repo["description"],
          "default_branch" => repo["default_branch"],
          "private" => repo["private"] == true,
          "archived" => repo["archived"] == true,
          "fork" => repo["fork"] == true,
          "html_url" => repo["html_url"],
          "homepage" => repo["homepage"],
          "language" => repo["language"],
          "license" => repo["license"],
          "topics" => Array(repo["topics"]),
          "stargazers_count" => repo["stargazers_count"].to_i,
          "forks_count" => repo["forks_count"].to_i,
          "open_issues_count" => repo["open_issues_count"].to_i,
          "size" => repo["size"],
          "pushed_at" => repo["pushed_at"],
          "created_at" => repo["created_at"],
          "updated_at" => repo["updated_at"],
          "empty" => repo["size"].to_i.zero? && Array(repo["topics"]).empty?
        }
      end

      def parse_time(value)
        return nil if value.blank?
        return value.utc if value.is_a?(Time)

        Time.zone.parse(value.to_s)&.utc
      rescue ArgumentError
        nil
      end

      def readable_error(error)
        case error
        when ActiveRecord::RecordInvalid
          error.record.errors.full_messages.to_sentence
        else
          error.message.presence || error.class.name
        end
      end
  end
end
