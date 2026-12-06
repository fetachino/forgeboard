module Maintenance
  # Bounded retention for append-only evidence. The latest snapshots are always
  # kept; older rows are pruned only after their configured age. This keeps
  # Solid Queue and the primary database predictable under sustained volume.
  class RetentionJob < ApplicationJob
    queue_as :default
    limits_concurrency to: 1, key: "evidence-retention", duration: 30.minutes

    def perform
      snapshot_keep = ENV.fetch("FORGEBOARD_SNAPSHOT_KEEP", "20").to_i.clamp(5, 500)
      snapshot_days = ENV.fetch("FORGEBOARD_SNAPSHOT_RETENTION_DAYS", "180").to_i.clamp(7, 3_650)
      webhook_days = ENV.fetch("FORGEBOARD_WEBHOOK_RETENTION_DAYS", "30").to_i.clamp(7, 365)

      Repository.find_each do |repository|
        ids = repository.snapshots.recent.offset(snapshot_keep).pluck(:id)
        next if ids.empty?

        repository.snapshots.where(id: ids)
                  .where("captured_at < ?", snapshot_days.days.ago)
                  .find_each(&:destroy!)
      end

      WebhookEvent.where(received_at: ...webhook_days.days.ago)
                  .where(status: %w[processed ignored failed])
                  .in_batches(of: 1_000)
                  .delete_all
    end
  end
end
