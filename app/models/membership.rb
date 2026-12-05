class Membership < ApplicationRecord
  ROLES = %w[owner admin member].freeze

  belongs_to :workspace, inverse_of: :memberships
  belongs_to :user, inverse_of: :memberships

  validates :role, presence: true, inclusion: { in: ROLES }
  validates :user_id, uniqueness: { scope: :workspace_id }

  scope :owners, -> { where(role: "owner") }

  def owner?
    role == "owner"
  end
end
