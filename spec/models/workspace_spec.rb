require "rails_helper"

RSpec.describe Workspace, type: :model do
  describe "validations" do
    it "normalizes the slug and requires a URL-safe value" do
      workspace = build(:workspace, slug: "  ENGINEERING-2026 ")
      expect(workspace).to be_valid
      expect(workspace.slug).to eq("engineering-2026")

      workspace.slug = "Not Valid!"
      expect(workspace).not_to be_valid
    end

    it "requires a unique slug" do
      create(:workspace, slug: "engineering")
      duplicate = build(:workspace, slug: "engineering")

      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:slug]).to be_present
    end
  end

  describe "membership" do
    it "recognizes owners and members" do
      owner = create(:user)
      member = create(:user)
      workspace = create(:workspace, owner: owner)
      create(:membership, workspace: workspace, user: member, role: "member")

      expect(workspace).to be_owner(owner)
      expect(workspace).to be_member(member)
      expect(workspace).not_to be_member(create(:user))
      expect(workspace).not_to be_owner(member)
    end
  end

  describe "health aggregation" do
    it "averages the latest assessment per repository" do
      workspace = create(:workspace)
      first = create(:repository, workspace: workspace)
      second = create(:repository, workspace: workspace)
      create(:health_assessment, repository: first, overall_score: 80, snapshot: create(:repository_snapshot, repository: first))
      create(:health_assessment, repository: first, overall_score: 40, computed_at: 1.day.ago, snapshot: create(:repository_snapshot, repository: first, captured_at: 2.days.ago))
      create(:health_assessment, repository: second, overall_score: 70, snapshot: create(:repository_snapshot, repository: second))

      expect(workspace.average_health_score).to eq(75)
    end

    it "returns nil when no repository has an assessment" do
      expect(create(:workspace).average_health_score).to be_nil
    end

    it "counts repositories with a completed isolated execution" do
      workspace = create(:workspace)
      repository = create(:repository, workspace: workspace)
      create(:verification_run, :verified, repository: repository)
      create(:repository, workspace: workspace)

      expect(workspace.verified_repository_count).to eq(1)
    end
  end
end
