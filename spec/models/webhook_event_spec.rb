require "rails_helper"

RSpec.describe WebhookEvent, type: :model do
  it "only supports the events Forgeboard can act on" do
    expect(build(:webhook_event, event: "push")).to be_supported
    expect(build(:webhook_event, event: "ping")).not_to be_supported
  end

  it "enforces delivery deduplication at the database boundary" do
    existing = create(:webhook_event, delivery_id: "abc-123")
    duplicate = build(:webhook_event, delivery_id: existing.delivery_id)

    expect(duplicate).not_to be_valid
    expect { duplicate.save!(validate: false) }.to raise_error(ActiveRecord::RecordNotUnique)
  end

  it "resolves the repository from the payload when the association is absent" do
    event = build(:webhook_event, repository: nil, payload: { "repository" => { "full_name" => "Rails/Solid_Queue" } })

    expect(event.repository_full_name).to eq("rails/solid_queue")
  end

  it "detects oversized payloads" do
    event = build(:webhook_event, payload: { "body" => "x" * (WebhookEvent::MAX_PAYLOAD_BYTES + 1) })

    expect(event).to be_payload_oversized
  end
end
