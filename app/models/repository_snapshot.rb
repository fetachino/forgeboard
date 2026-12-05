class RepositorySnapshot < ApplicationRecord
  belongs_to :repository, inverse_of: :snapshots
  has_many :metrics, class_name: "RepositoryMetric", dependent: :destroy, inverse_of: :snapshot
  has_one :health_assessment, dependent: :nullify, inverse_of: :snapshot

  validates :captured_at, presence: true
  validates :payload, presence: true

  scope :recent, -> { order(captured_at: :desc) }

  def documentation
    payload.fetch("documentation", {})
  end

  def tree_signals
    payload.fetch("tree", {})
  end

  def workflow_evidence
    payload.fetch("workflows", {})
  end

  def availability
    self[:availability].presence || payload.fetch("availability", {})
  end

  def counts
    payload.fetch("counts", {})
  end

  def readme
    documentation.fetch("readme", {})
  end

  def fetched_at
    payload["fetched_at"]
  end

  def commit_sha
    self[:commit_sha].presence || counts["head_sha"]
  end

  def available?(key)
    availability.fetch(key.to_s, true) != false
  end
end
