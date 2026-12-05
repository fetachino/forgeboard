require "rails_helper"

RSpec.describe Repository, type: :model do
  it "derives name and owner when only a full name is supplied" do
    repository = build(:repository, full_name: "rails/solid_queue", name: nil, owner_login: nil)
    repository.valid?

    expect(repository.name).to eq("solid_queue")
    expect(repository.owner_login).to eq("rails")
  end

  it "rejects duplicate full names inside a workspace" do
    workspace = create(:workspace)
    create(:repository, workspace: workspace, full_name: "rails/solid_queue")
    duplicate = build(:repository, workspace: workspace, full_name: "rails/solid_queue")

    expect(duplicate).not_to be_valid
    expect(duplicate.errors[:full_name]).to be_present
  end

  it "reports sync and analysis state honestly" do
    repository = build(:repository, sync_status: "queued", analysis_status: "idle")
    expect(repository).to be_sync_in_progress
    expect(repository.status_label).to eq("Syncing")

    repository.sync_status = "failed"
    expect(repository.status_label).to eq("Sync failed")

    repository.sync_status = "completed"
    repository.synced_at = Time.zone.parse("2026-12-01 12:00:00 UTC")
    expect(repository.status_label).to match(/Synced Dec 1/)
  end

  it "uses the newest snapshot and assessment" do
    repository = create(:repository)
    old_snapshot = create(:repository_snapshot, repository: repository, captured_at: 2.days.ago)
    new_snapshot = create(:repository_snapshot, repository: repository, captured_at: 1.hour.ago)
    create(:health_assessment, repository: repository, snapshot: old_snapshot, overall_score: 50)
    assessment = create(:health_assessment, repository: repository, snapshot: new_snapshot, overall_score: 90)

    expect(repository.latest_snapshot).to eq(new_snapshot)
    expect(repository.latest_assessment).to eq(assessment)
    expect(repository.score).to eq(90)
  end

  it "encrypts the webhook secret at rest" do
    repository = create(:repository, webhook_secret: "super-secret-value")

    raw = Repository.connection.select_value("SELECT webhook_secret FROM repositories WHERE id = #{repository.id}")
    expect(raw).not_to include("super-secret-value")
    expect(repository.reload.webhook_secret).to eq("super-secret-value")
  end
end
