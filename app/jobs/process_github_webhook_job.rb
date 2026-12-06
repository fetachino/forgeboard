class ProcessGithubWebhookJob < ApplicationJob
  queue_as :webhooks
  limits_concurrency to: 1, key: ->(event_id) { "github-webhook-#{event_id}" }, duration: 5.minutes

  def perform(event_id)
    event = WebhookEvent.find_by(id: event_id)
    return if event.nil? || event.processed? || event.ignored?

    event.update!(status: "processing", error_message: nil)
    repositories = Repository.where(full_name: event.repository_full_name).to_a

    if repositories.empty?
      event.update!(
        status: "ignored",
        error_message: "Repository is no longer connected to a workspace.",
        processed_at: Time.current
      )
      return
    end

    unless event.supported?
      event.update!(
        status: "ignored",
        error_message: "#{event.event} events are acknowledged but do not trigger a sync.",
        processed_at: Time.current
      )
      return
    end

    repositories.each do |repository|
      next if repository.sync_in_progress?

      repository.update_columns(sync_status: "queued", sync_error: nil, updated_at: Time.current)
      SyncRepositoryJob.perform_later(repository.id, trigger: "webhook")
    end

    event.update!(
      status: "processed",
      repository: event.repository || repositories.first,
      processed_at: Time.current,
      error_message: nil
    )
    repositories.map(&:workspace).uniq.each do |workspace|
      WorkspaceUpdates.broadcast_event(
        workspace,
        title: "#{event.event.tr("_", " ").capitalize} sync queued",
        detail: "The periodic sync remains authoritative; this webhook shortened the wait for #{repositories.map(&:full_name).to_sentence}.",
        provenance: "github",
        at: event.processed_at
      )
    end
  rescue => error
    event&.update!(
      status: "failed",
      error_message: error.message.truncate(1_000),
      processed_at: Time.current
    )
    raise
  end
end
