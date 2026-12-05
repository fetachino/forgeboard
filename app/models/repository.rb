class Repository < ApplicationRecord
  SYNC_STATUSES = %w[idle queued running completed failed].freeze
  ANALYSIS_STATUSES = %w[idle queued running completed failed].freeze
  STALE_SYNC_AFTER = 15.minutes

  belongs_to :workspace, inverse_of: :repositories
  belongs_to :added_by, class_name: "User", optional: true, inverse_of: :added_repositories

  has_many :snapshots, -> { order(captured_at: :desc) },
           class_name: "RepositorySnapshot", dependent: :destroy, inverse_of: :repository
  has_many :metrics, class_name: "RepositoryMetric", dependent: :destroy, inverse_of: :repository
  has_many :health_assessments, dependent: :destroy, inverse_of: :repository
  has_many :commits, class_name: "RepositoryCommit", dependent: :destroy, inverse_of: :repository
  has_many :releases, dependent: :destroy, inverse_of: :repository
  has_many :pull_requests, dependent: :destroy, inverse_of: :repository
  has_many :workflow_runs, dependent: :destroy, inverse_of: :repository
  has_many :verification_runs, dependent: :destroy, inverse_of: :repository
  has_many :webhook_events, dependent: :nullify, inverse_of: :repository

  enum :sync_status, {
    idle: "idle",
    queued: "queued",
    running: "running",
    completed: "completed",
    failed: "failed"
  }, prefix: :sync

  enum :analysis_status, {
    idle: "idle",
    queued: "queued",
    running: "running",
    completed: "completed",
    failed: "failed"
  }, prefix: :analysis

  encrypts :webhook_secret

  normalizes :full_name, with: ->(full_name) { full_name.to_s.strip.downcase.sub(%r{\.git\z}, "").sub(%r{\A/}, "").sub(%r{/\z}, "") }

  before_validation :derive_identity

  validates :full_name, presence: true,
            format: { with: %r{\A[a-zA-Z0-9_.-]+/[a-zA-Z0-9_.-]+\z} },
            uniqueness: { scope: :workspace_id, case_sensitive: false }
  validates :name, presence: true
  validates :owner_login, presence: true
  validates :github_id, uniqueness: { scope: :workspace_id }, allow_nil: true

  scope :synced, -> { where.not(synced_at: nil) }
  scope :with_health, -> { includes(:health_assessments) }

  def latest_snapshot
    snapshots.first
  end

  def latest_assessment
    health_assessments.order(computed_at: :desc).first
  end

  def latest_verified_run
    verification_runs.where(status: "completed", outcome: "verified").order(finished_at: :desc).first
  end

  def latest_verification_run
    verification_runs.order(created_at: :desc).first
  end

  def latest_commit
    commits.order(committed_at: :desc).first
  end

  def latest_release
    releases.order(published_at: :desc).first
  end

  def github_url
    html_url.presence || "https://github.com/#{full_name}"
  end

  def github_token
    added_by&.github_token.presence || ENV["GITHUB_TOKEN"].presence
  end

  def webhook_secret_configured?
    webhook_secret.present? || ENV["GITHUB_WEBHOOK_SECRET"].present?
  end

  def effective_webhook_secret
    webhook_secret.presence || ENV["GITHUB_WEBHOOK_SECRET"].presence
  end

  def sync_in_progress?
    sync_queued? || sync_running?
  end

  def analysis_in_progress?
    analysis_queued? || analysis_running?
  end

  def sync_stale?
    sync_running? && sync_started_at.present? && sync_started_at < STALE_SYNC_AFTER.ago
  end

  def fresh?
    synced_at.present? && synced_at > 24.hours.ago
  end

  def score
    latest_assessment&.overall_score
  end

  def status_label
    return "Syncing" if sync_in_progress?
    return "Sync failed" if sync_failed?
    return "Awaiting sync" if synced_at.nil?

    "Synced #{ActiveSupport::TimeZone["UTC"].at(synced_at.to_i).strftime("%b %-d, %H:%M UTC")}"
  end

  private

    def derive_identity
      return if full_name.blank?

      parts = full_name.split("/")
      return unless parts.length == 2

      self.name = parts.last if name.blank?
      self.owner_login = parts.first if owner_login.blank?
    end
end
