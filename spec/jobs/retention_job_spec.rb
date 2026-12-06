require "rails_helper"

RSpec.describe Maintenance::RetentionJob, type: :job do
  it "keeps the newest snapshots and prunes old webhook payloads" do
    repository = create(:repository)
    23.times do
      create(:repository_snapshot, repository: repository, captured_at: 400.days.ago)
    end
    old_event = create(:webhook_event, repository: repository, status: "processed", received_at: 60.days.ago)
    recent_event = create(:webhook_event, repository: repository, status: "processed", received_at: 2.days.ago)

    described_class.perform_now

    expect(repository.snapshots.count).to eq(20)
    expect(WebhookEvent.exists?(old_event.id)).to be(false)
    expect(WebhookEvent.exists?(recent_event.id)).to be(true)
  end
end
