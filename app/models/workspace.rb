class Workspace < ApplicationRecord
  belongs_to :owner, class_name: "User", inverse_of: :owned_workspaces

  has_many :memberships, dependent: :destroy
  has_many :users, through: :memberships
  has_many :repositories, dependent: :destroy
  has_many :health_assessments, through: :repositories

  normalizes :slug, with: ->(slug) { slug.to_s.strip.downcase }

  validates :name, presence: true, length: { maximum: 80 }
  validates :slug, presence: true,
            uniqueness: true,
            format: { with: /\A[a-z0-9-]{3,80}\z/ }

  scope :alphabetical, -> { order(:name) }

  def to_param
    slug
  end

  def member?(user)
    return false if user.nil?
    memberships.exists?(user_id: user.id)
  end

  def owner?(user)
    owner_id == user&.id
  end

  def latest_assessments
    HealthAssessment.where(repository_id: repositories.select(:id))
                    .order(computed_at: :desc)
  end

  def average_health_score
    scores = repositories.filter_map { |repository| repository.latest_assessment&.overall_score }
    return nil if scores.empty?

    (scores.sum / scores.size.to_f).round
  end

  def verified_repository_count
    repositories.count { |repository| repository.latest_verified_run.present? }
  end
end
