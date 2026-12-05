class User < ApplicationRecord
  has_secure_password

  has_many :sessions, dependent: :destroy
  has_many :memberships, dependent: :destroy
  has_many :workspaces, through: :memberships
  has_many :owned_workspaces, class_name: "Workspace", foreign_key: :owner_id,
           inverse_of: :owner, dependent: :restrict_with_error
  has_many :added_repositories, class_name: "Repository", foreign_key: :added_by_id,
           inverse_of: :added_by, dependent: :nullify
  has_many :verification_runs, foreign_key: :initiated_by_id,
           inverse_of: :initiated_by, dependent: :nullify

  encrypts :github_token

  normalizes :email_address, with: ->(email) { email.to_s.strip.downcase }

  validates :email_address, presence: true,
            uniqueness: { case_sensitive: false },
            format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :name, presence: true, length: { maximum: 80 }
  validates :password, length: { minimum: 10 }, allow_nil: true

  after_create :provision_personal_workspace

  def display_name
    name.presence || email_address.to_s.split("@").first.presence || "Engineer"
  end

  def github_connected?
    github_token.present?
  end

  def personal_workspace
    owned_workspaces.order(:created_at).first || workspaces.order(:created_at).first
  end

  private

    def provision_personal_workspace
      return if workspaces.exists?

      base = display_name.parameterize.presence || "workspace"
      slug = "#{base}-#{SecureRandom.alphanumeric(5).downcase}"
      workspace = Workspace.create!(
        owner: self,
        name: "#{display_name}'s workspace",
        slug: slug
      )
      memberships.create!(workspace: workspace, role: "owner")
    end
end
