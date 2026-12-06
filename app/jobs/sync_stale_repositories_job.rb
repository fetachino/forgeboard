class SyncStaleRepositoriesJob < ApplicationJob
  queue_as :sync
  limits_concurrency to: 1, key: "stale-repository-refresh", duration: 5.minutes

  def perform
    interval = ENV.fetch("FORGEBOARD_REFRESH_INTERVAL_MINUTES", "30").to_i.clamp(5, 1_440).minutes
    limit = ENV.fetch("FORGEBOARD_REFRESH_BATCH_SIZE", "25").to_i.clamp(1, 250)
    stale = Repository.where("synced_at IS NULL OR synced_at < ?", interval.ago)
                     .where.not(sync_status: %w[queued running])
                     .order(:synced_at)
                     .limit(limit)

    stale.to_a.each do |repository|
      next unless repository.sync_status.in?(%w[idle completed failed])
      repository.update_columns(sync_status: "queued", sync_error: nil, updated_at: Time.current)
      SyncRepositoryJob.perform_later(repository.id, trigger: "scheduled")
    end
  end
end
