class RepositoryMetric < ApplicationRecord
  SOURCES = %w[github forgeboard verification].freeze

  belongs_to :repository, inverse_of: :metrics
  belongs_to :snapshot, class_name: "RepositorySnapshot", optional: true, inverse_of: :metrics

  validates :name, presence: true
  validates :source, inclusion: { in: SOURCES }
  validates :observed_at, presence: true
  validates :name, uniqueness: { scope: :snapshot_id }, allow_nil: true

  scope :named, ->(name) { where(name: name) }
  scope :latest_first, -> { order(observed_at: :desc) }

  def numeric_value
    value&.to_f
  end
end
