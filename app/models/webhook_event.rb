class WebhookEvent < ApplicationRecord
  SUPPORTED_EVENTS = %w[push release pull_request workflow_run].freeze
  MAX_PAYLOAD_BYTES = 1.megabyte

  belongs_to :repository, optional: true, inverse_of: :webhook_events

  enum :status, {
    pending: "pending",
    processing: "processing",
    processed: "processed",
    ignored: "ignored",
    failed: "failed"
  }

  validates :delivery_id, presence: true, uniqueness: true
  validates :event, presence: true
  validates :received_at, presence: true

  scope :recent, -> { order(received_at: :desc) }

  def supported?
    SUPPORTED_EVENTS.include?(event)
  end

  def payload_oversized?
    payload.to_json.bytesize > MAX_PAYLOAD_BYTES
  end

  def repository_full_name
    payload.dig("repository", "full_name").to_s.downcase.presence || repository&.full_name
  end
end
