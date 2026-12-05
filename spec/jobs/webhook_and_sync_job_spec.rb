require "rails_helper"

RSpec.describe ProcessGithubWebhookJob do
  let(:repository) { create(:repository, sync_status: "completed") }

  it "queues a sync for a supported event and marks the delivery processed" do
    event = create(:webhook_event, repository: repository, event: "push", status: "pending",
                                   payload: { "repository" => { "full_name" => repository.full_name } })

    expect {
      described_class.perform_now(event.id)
    }.to have_enqueued_job(SyncRepositoryJob).with(repository.id, trigger: "webhook")

    expect(event.reload).to be_processed
    expect(repository.reload.sync_status).to eq("queued")
  end

  it "acknowledges unsupported events without syncing" do
    event = create(:webhook_event, repository: repository, event: "ping", status: "pending",
                                   payload: { "repository" => { "full_name" => repository.full_name } })

    expect {
      described_class.perform_now(event.id)
    }.not_to have_enqueued_job(SyncRepositoryJob)

    expect(event.reload).to be_ignored
    expect(event.error_message).to match(/do not trigger a sync/)
  end

  it "ignores a delivery when its repository has been disconnected" do
    event = create(:webhook_event, repository: repository, status: "pending",
                                   payload: { "repository" => { "full_name" => "gone/repository" } })

    described_class.perform_now(event.id)

    expect(event.reload).to be_ignored
    expect(event.error_message).to match(/no longer connected/)
  end
end

RSpec.describe ReproducibilityVerificationJob do
  it "does nothing for an already terminal run" do
    run = create(:verification_run, :verified, status: "completed")

    expect {
      described_class.perform_now(run.id)
    }.not_to change { run.reload.updated_at }
  end
end
