module WorkspaceUpdates
  # Broadcasts short-lived UI notifications over the same Turbo Stream the
  # workspace is subscribed to. The database remains the durable record; a
  # disconnected client sees the same evidence after its next page load.
  def self.broadcast_event(workspace, title:, detail:, provenance: "forgeboard", url: nil, at: Time.current)
    return if workspace.nil?

    Turbo::StreamsChannel.broadcast_prepend_to(
      [ workspace, :updates ],
      target: "live-events",
      partial: "shared/live_event",
      locals: {
        title: title,
        detail: detail,
        provenance: provenance,
        url: url,
        at: at,
        key: "#{at.to_i}-#{SecureRandom.hex(4)}"
      }
    )
  rescue => error
    Rails.logger.warn("[forgeboard] live update failed workspace=#{workspace.id}: #{error.class}: #{error.message}")
  end
end
