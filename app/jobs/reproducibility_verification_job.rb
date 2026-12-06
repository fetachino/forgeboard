class ReproducibilityVerificationJob < ApplicationJob
  queue_as :verification
  limits_concurrency to: 1, key: ->(run_id) { "reproducibility-verification-#{run_id}" }, duration: 30.minutes

  def perform(run_id)
    run = VerificationRun.find_by(id: run_id)
    return if run.nil? || run.terminal?

    Reproducibility::Processor.new(run).call
  rescue ActiveRecord::RecordNotFound
    Rails.logger.info("[forgeboard] verification run #{run_id} no longer exists")
  rescue => error
    run&.update_columns(
      status: "failed",
      outcome: "failed",
      error_message: error.message.truncate(2_000),
      finished_at: Time.current,
      updated_at: Time.current
    )
    Rails.logger.error("[forgeboard] verification job failed run=#{run_id}: #{error.class}: #{error.message}")
  end
end
