require "rails_helper"

RSpec.describe WorkspaceUpdates do
  let(:workspace) { create(:workspace) }

  it "broadcasts a durable-looking live event to the workspace stream" do
    expect(Turbo::StreamsChannel).to receive(:broadcast_prepend_to).with(
      [ workspace, :updates ],
      hash_including(
        target: "live-events",
        partial: "shared/live_event",
        locals: hash_including(title: "Sync completed", provenance: "github")
      )
    )

    described_class.broadcast_event(workspace, title: "Sync completed", detail: "Done.", provenance: "github")
  end

  it "does not let a broadcasting failure break the caller" do
    allow(Turbo::StreamsChannel).to receive(:broadcast_prepend_to).and_raise(StandardError, "cable down")

    expect {
      described_class.broadcast_event(workspace, title: "Sync completed", detail: "Done.")
    }.not_to raise_error
  end
end
