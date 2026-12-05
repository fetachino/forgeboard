module Repositories
  # Builds a single chronological activity stream from the normalized evidence
  # rows and verification history. Every entry keeps its provenance.
  class Timeline
    Event = Struct.new(:occurred_at, :kind, :title, :detail, :url, :provenance, :status, keyword_init: true) do
      def at
        occurred_at
      end
    end

    def initialize(repository, limit: 80)
      @repository = repository
      @limit = limit
    end

    def call
      events = []
      events.concat(commit_events)
      events.concat(release_events)
      events.concat(pull_request_events)
      events.concat(workflow_events)
      events.concat(verification_events)
      events.concat(webhook_events)

      events.compact
        .reject { |event| event.occurred_at.nil? }
        .sort_by(&:occurred_at)
        .reverse
        .first(@limit)
    end

    private

      def commit_events
        @repository.commits.order(committed_at: :desc).limit(25).map do |commit|
          Event.new(
            occurred_at: commit.committed_at,
            kind: "commit",
            title: commit.summary_line.presence || "Commit #{commit.short_sha}",
            detail: "#{commit.short_sha} · #{commit.author_login.presence || commit.author_name.presence || "unknown author"}",
            url: commit.html_url,
            provenance: "github",
            status: nil
          )
        end
      end

      def release_events
        @repository.releases.published.recent.limit(15).map do |release|
          Event.new(
            occurred_at: release.published_at,
            kind: "release",
            title: "Released #{release.tag_name}",
            detail: release.name.presence || (release.prerelease? ? "Prerelease" : "Published release"),
            url: release.html_url,
            provenance: "github",
            status: release.prerelease? ? "prerelease" : nil
          )
        end
      end

      def pull_request_events
        @repository.pull_requests.recent.limit(20).map do |pull|
          Event.new(
            occurred_at: pull.merged_at || pull.github_updated_at || pull.github_created_at,
            kind: "pull_request",
            title: pull.title.presence || "Pull request ##{pull.number}",
            detail: "##{pull.number} · #{pull.merged_at ? "merged" : pull.state} · @#{pull.author_login || "unknown"}",
            url: pull.html_url,
            provenance: "github",
            status: pull.state
          )
        end
      end

      def workflow_events
        @repository.workflow_runs.completed.recent.limit(20).map do |run|
          Event.new(
            occurred_at: run.run_started_at,
            kind: "workflow_run",
            title: "#{run.name.presence || "Workflow"} #{run.conclusion}",
            detail: "GitHub Actions on #{run.branch.presence || "unknown branch"}",
            url: run.html_url,
            provenance: "github",
            status: run.conclusion
          )
        end
      end

      def verification_events
        @repository.verification_runs.completed.recent.limit(12).map do |run|
          Event.new(
            occurred_at: run.finished_at || run.created_at,
            kind: "verification",
            title: "Verification: #{run.outcome_label}",
            detail: run.summary.presence || "Verification run ##{run.id}",
            url: nil,
            provenance: "verification",
            status: run.outcome
          )
        end
      end

      def webhook_events
        @repository.webhook_events.recent.limit(12).map do |event|
          Event.new(
            occurred_at: event.received_at,
            kind: "webhook",
            title: "Webhook: #{event.event}#{event.action.present? ? ".#{event.action}" : ""}",
            detail: "Delivery #{event.delivery_id.first(12)}… · #{event.status}",
            url: nil,
            provenance: "github",
            status: event.status
          )
        end
      end
  end
end
