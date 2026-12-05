class WorkflowRun < ApplicationRecord
  belongs_to :repository, inverse_of: :workflow_runs

  COMPLETED_STATUSES = %w[completed].freeze
  SUCCESS = "success".freeze
  FAILURE_CONCLUSIONS = %w[failure timed_out startup_failure action_required].freeze

  validates :github_run_id, presence: true, uniqueness: { scope: :repository_id }

  scope :recent, -> { order(run_started_at: :desc) }
  scope :completed, -> { where(status: "completed") }
  scope :successful, -> { completed.where(conclusion: SUCCESS) }
  scope :failed, -> { completed.where(conclusion: FAILURE_CONCLUSIONS) }

  def completed?
    status == "completed"
  end

  def successful?
    conclusion == SUCCESS
  end

  def failed?
    FAILURE_CONCLUSIONS.include?(conclusion)
  end

  def duration_seconds
    return nil unless run_started_at && updated_at

    (updated_at - run_started_at).round
  end
end
