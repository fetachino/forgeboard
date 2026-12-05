class VerificationRun < ApplicationRecord
  MODES = %w[inspection isolated_execution].freeze
  STATUSES = %w[queued running completed failed].freeze
  OUTCOMES = %w[verified inspection_only failed unavailable].freeze
  SAFE_COMMAND_PREFIXES = [
    "bundle exec", "bundle install", "bin/rails", "bin/rake", "rake", "ruby",
    "npm", "yarn", "pnpm", "npx", "pytest", "python -m pytest",
    "go test", "go build", "cargo test", "cargo build", "make",
    "mvn", "./gradlew", "gradle", "mix", "composer", "phpunit",
    "dotnet", "cmake", "meson", "ninja", "swift build", "swift test"
  ].freeze
  SHELL_CONTROL = /[;&|`$<>\n\r]/

  belongs_to :repository, inverse_of: :verification_runs
  belongs_to :initiated_by, class_name: "User", optional: true, inverse_of: :verification_runs

  has_many :steps, -> { order(:position) }, class_name: "VerificationStep",
           dependent: :destroy, inverse_of: :verification_run

  enum :mode, { inspection: "inspection", isolated_execution: "isolated_execution" }
  enum :status, { queued: "queued", running: "running", completed: "completed", failed: "failed" }
  enum :outcome, {
    verified: "verified",
    inspection_only: "inspection_only",
    failed: "failed",
    unavailable: "unavailable"
  }, prefix: :outcome, allow_nil: true

  validates :mode, presence: true
  validates :status, presence: true
  validates :outcome, inclusion: { in: OUTCOMES }, allow_nil: true
  validate :commands_are_safe

  scope :recent, -> { order(created_at: :desc) }
  scope :completed, -> { where(status: "completed") }

  def executed?
    steps.any? { |step| step.command? && step.status != "skipped" }
  end

  def terminal?
    completed? || failed?
  end

  def duration_seconds
    return nil unless started_at

    ((finished_at || Time.current) - started_at).round
  end

  def outcome_label
    {
      "verified" => "Verified by execution",
      "inspection_only" => "Inspection only",
      "failed" => "Verification failed",
      "unavailable" => "Execution unavailable",
      nil => "Not finished"
    }.fetch(outcome)
  end

  def status_label
    return "Queued" if queued?
    return "Running" if running?
    return "Completed" if completed?

    "Failed"
  end

  def commands
    [ build_command, test_command ].compact_blank
  end

  private

    def commands_are_safe
      return if mode == "inspection"

      if isolated_execution? && test_command.blank?
        errors.add(:base, "An isolated execution requires a test command")
      end

      commands.each do |command|
        normalized = command.strip
        if normalized.length > 300
          errors.add(:base, "Verification commands must be 300 characters or fewer")
        elsif normalized.match?(SHELL_CONTROL)
          errors.add(:base, "Verification commands cannot contain shell control characters")
        elsif normalized.match?(/(?:gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,})/)
          errors.add(:base, "Verification commands must not contain credentials")
        elsif SAFE_COMMAND_PREFIXES.none? { |prefix| normalized.start_with?(prefix) }
          errors.add(:base, "Verification commands must start with a supported build or test command")
        end
      end
    end
end
