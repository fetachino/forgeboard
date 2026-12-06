class SyncRepositoryJob < ApplicationJob
  queue_as :sync
  limits_concurrency to: 1, key: ->(repository_id) { "repository-sync-#{repository_id}" }, duration: 15.minutes

  def perform(repository_id, trigger: "manual")
    repository = Repository.find(repository_id)
    if repository.sync_running? && !repository.sync_stale?
      Rails.logger.info("[forgeboard] sync already running for repository=#{repository.id}")
      return
    end

    wait = Github::RateLimitBudget.wait_seconds
    if wait.positive?
      repository.update_columns(
        sync_status: "queued",
        sync_error: "GitHub API budget is reserved until #{wait.seconds.from_now.utc.iso8601}. The sync is deferred, not failed.",
        updated_at: Time.current
      )
      self.class.set(wait: wait.seconds).perform_later(repository_id, trigger: trigger)
      Rails.logger.info("[forgeboard] sync deferred repository=#{repository_id} wait=#{wait}s")
      return
    end

    WorkspaceUpdates.broadcast_event(
      repository.workspace,
      title: "GitHub sync started",
      detail: "Fetching paginated commits, releases, pull requests, workflows, lockfiles and policy evidence for #{repository.full_name}.",
      provenance: "github"
    )
    Repositories::Synchronizer.new(repository).call
    WorkspaceUpdates.broadcast_event(
      repository.workspace,
      title: "GitHub sync completed",
      detail: "#{repository.full_name} was refreshed at #{Time.current.utc.iso8601}. Analysis is running now.",
      provenance: "github"
    )
    AnalyzeRepositoryJob.perform_later(repository.id)
  rescue Github::Client::RateLimited => error
    repository&.update_columns(
      sync_status: "failed",
      sync_error: "GitHub rate limit reached; Forgeboard will retry automatically.",
      updated_at: Time.current
    )
    if executions < 3
      retry_job(wait: rate_limit_wait(error))
    else
      raise
    end
  rescue Github::Client::NetworkError, Github::Client::ServerError => error
    repository&.update_columns(
      sync_status: "failed",
      sync_error: error.message.truncate(500),
      updated_at: Time.current
    )
    if executions < 3
      retry_job(wait: (30 * [ executions, 1 ].max).seconds)
    else
      raise
    end
  rescue Github::Client::Unauthorized, Github::Client::Forbidden, Github::Client::NotFound => error
    repository&.update_columns(
      sync_status: "failed",
      sync_error: error.message.truncate(1_000),
      updated_at: Time.current
    )
    Rails.logger.warn("[forgeboard] sync unavailable repository=#{repository_id}: #{error.message}")
  rescue ActiveRecord::RecordInvalid => error
    repository&.update_columns(
      sync_status: "failed",
      sync_error: error.record.errors.full_messages.to_sentence.truncate(1_000),
      updated_at: Time.current
    )
    raise
  end

  private

    def rate_limit_wait(error)
      seconds = if error.resets_at.present?
        [ error.resets_at - Time.current, 60 ].max
      else
        5.minutes
      end
      [ seconds, 30.minutes.to_i ].min.seconds
    end
end
