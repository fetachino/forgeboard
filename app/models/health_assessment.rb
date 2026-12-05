class HealthAssessment < ApplicationRecord
  belongs_to :repository, inverse_of: :health_assessments
  belongs_to :snapshot, class_name: "RepositorySnapshot", optional: true, inverse_of: :health_assessment

  validates :overall_score, presence: true,
            numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: 100 }
  validates :grade, :status, :confidence, :methodology_version, presence: true
  validates :coverage, numericality: { in: 0..100 }
  validates :computed_at, presence: true
  validates :snapshot_id, uniqueness: true, allow_nil: true

  scope :recent, -> { order(computed_at: :desc) }
  scope :for_repository, ->(repository) { where(repository: repository) }

  def category(key)
    categories.find { |category| category["key"].to_s == key.to_s }
  end

  def available_categories
    categories.select { |category| category["score"].present? }
  end

  def unavailable_categories
    categories.select { |category| category["score"].blank? }
  end

  def category_score(key)
    category(key)&.fetch("score", nil)
  end

  def verified?
    verified
  end

  def summary
    "Weighted across #{available_categories.size} of #{categories.size} categories " \
      "(#{coverage}% of the methodology's weight)."
  end
end
