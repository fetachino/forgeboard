class RepositoryCommit < ApplicationRecord
  belongs_to :repository, inverse_of: :commits

  validates :sha, presence: true, uniqueness: { scope: :repository_id }
  validates :committed_at, presence: true

  scope :recent, -> { order(committed_at: :desc) }

  def short_sha
    sha.to_s.first(7)
  end

  def summary_line
    message.to_s.lines.first.to_s.strip.truncate(110)
  end
end
