require "rails_helper"

RSpec.describe Repositories::Connector do
  let(:user) { create(:user) }
  let(:workspace) { create(:workspace, owner: user) }

  it "normalizes full URLs, SCP syntax and git suffixes" do
    [
      "https://github.com/Rails/Solid_Queue.git",
      "git@github.com:rails/solid_queue.git",
      "rails/solid_queue/"
    ].each do |input|
      connector = described_class.new(workspace: workspace, full_name: input, user: user)

      expect { connector.call }.to have_enqueued_job(SyncRepositoryJob)
      workspace.repositories.destroy_all
    end
  end

  it "creates a queued repository and enqueues the first sync" do
    expect {
      @repository = described_class.new(workspace: workspace, full_name: "https://github.com/rails/solid_queue", user: user).call
    }.to have_enqueued_job(SyncRepositoryJob)

    expect(@repository).to be_persisted
    expect(@repository.full_name).to eq("rails/solid_queue")
    expect(@repository.sync_status).to eq("queued")
    expect(@repository.added_by).to eq(user)
  end

  it "rejects duplicates in the same workspace" do
    create(:repository, workspace: workspace, full_name: "rails/solid_queue")
    connector = described_class.new(workspace: workspace, full_name: "rails/solid_queue", user: user)

    expect { connector.call }.to raise_error(Repositories::Connector::InvalidRepository, /already/)
  end

  it "rejects malformed names and traversal attempts" do
    [ "not-a-repo", "owner/name/extra", "owner/../name", "owner/name;rm", "" ].each do |input|
      connector = described_class.new(workspace: workspace, full_name: input, user: user)

      expect { connector.call }.to raise_error(Repositories::Connector::InvalidRepository)
    end
  end
end
