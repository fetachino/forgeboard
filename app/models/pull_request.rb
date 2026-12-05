class PullRequest < ApplicationRecord
  belongs_to :repository, inverse_of: :pull_requests

  validates :number, presence: true, uniqueness: { scope: :repository_id }
  validates :state, presence: true, inclusion: { in: %w[open closed merged] }

  scope :open, -> { where(state: "open") }
  scope :recent, -> { order(github_updated_at: :desc) }
end
