require "rails_helper"

RSpec.describe User, type: :model do
  describe "validations" do
    it "requires a unique email address" do
      existing = create(:user, email_address: "ada@example.com")
      duplicate = build(:user, email_address: existing.email_address.upcase)

      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:email_address]).to be_present
    end

    it "requires a password of at least 10 characters" do
      user = build(:user, password: "short", password_confirmation: "short")

      expect(user).not_to be_valid
      expect(user.errors[:password]).to be_present
    end
  end

  describe "workspace provisioning" do
    it "creates a personal workspace and owner membership" do
      user = create(:user, name: "Ada Lovelace")

      workspace = user.personal_workspace

      expect(workspace).to be_present
      expect(workspace.name).to eq("Ada Lovelace's workspace")
      expect(workspace.owner).to eq(user)
      expect(workspace).to be_owner(user)
    end
  end

  describe "#github_connected?" do
    it "is true only when a token is present" do
      expect(build(:user, :github_connected)).to be_github_connected
      expect(build(:user, github_token: nil)).not_to be_github_connected
    end
  end
end
