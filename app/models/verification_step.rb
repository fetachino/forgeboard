class VerificationStep < ApplicationRecord
  belongs_to :verification_run, inverse_of: :steps

  enum :kind, { inspection: "inspection", command: "command" }
  enum :status, {
    passed: "passed",
    warning: "warning",
    failed: "failed",
    skipped: "skipped",
    unavailable: "unavailable"
  }

  validates :name, presence: true
  validates :position, numericality: { only_integer: true, greater_than_or_equal_to: 0 }

  scope :ordered, -> { order(:position, :id) }

  def duration_label
    return "—" if duration_ms.nil?

    if duration_ms < 1_000
      "#{duration_ms} ms"
    else
      "#{format('%.1f', duration_ms / 1000.0)} s"
    end
  end
end
