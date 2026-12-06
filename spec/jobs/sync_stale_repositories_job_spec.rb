require "rails_helper"

RSpec.describe SyncStaleRepositoriesJob, type: :job do
  it "queues a sync for repositories whose evidence is stale" do
    stale = create(:repository, :synced, synced_at: 3.hours.ago)
    fresh = create(:repository, :synced, synced_at: 5.minutes.ago)

    expect {
      described_class.perform_now
    }.to have_enqueued_job(SyncRepositoryJob).with(stale.id, trigger: "scheduled")

    expect(fresh.reload.sync_status).to eq("completed")
  end
end
