class Release < ApplicationRecord
  belongs_to :repository, inverse_of: :releases

  validates :tag_name, presence: true, uniqueness: { scope: :repository_id }

  scope :published, -> { where(draft: false) }
  scope :recent, -> { order(published_at: :desc) }

  def semver?
    tag_name.to_s.match?(/\Av?\d+\.\d+\.\d+([-.+].*)?\z/)
  end
end
