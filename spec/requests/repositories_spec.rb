require "rails_helper"

RSpec.describe "Repositories", type: :request do
  let(:user) { create(:user) }
  let(:workspace) { user.personal_workspace }

  before { sign_in(user) }

  it "lists repositories in the workspace" do
    repository = create(:repository, workspace: workspace, full_name: "rails/solid_queue")
    get workspace_repositories_path(workspace)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("rails/solid_queue")
    expect(repository).to be_present
  end

  it "adds a public repository and enqueues its first sync" do
    expect {
      post workspace_repositories_path(workspace), params: { repository: { full_name: "https://github.com/rails/solid_queue.git" } }
    }.to change(Repository, :count).by(1).and have_enqueued_job(SyncRepositoryJob)

    repository = workspace.repositories.last
    expect(repository.full_name).to eq("rails/solid_queue")
    expect(response).to redirect_to(workspace_repository_path(workspace, repository))
  end

  it "shows a connection error instead of a 500 for malformed input" do
    post workspace_repositories_path(workspace), params: { repository: { full_name: "not a repository" } }

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.body).to include("Enter a GitHub repository")
  end

  it "surfaces the latest evidence on the overview" do
    repository = create(:repository, :synced, workspace: workspace, full_name: "acme/widgets")
    snapshot = create(:repository_snapshot, repository: repository)
    create(:health_assessment, repository: repository, snapshot: snapshot, overall_score: 82, grade: "B")
    get workspace_repository_path(workspace, repository)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("82")
    expect(response.body).to include("acme/widgets")
  end

  it "removes a repository" do
    repository = create(:repository, workspace: workspace)
    expect {
      delete workspace_repository_path(workspace, repository)
    }.to change(Repository, :count).by(-1)

    expect(response).to redirect_to(workspace_repositories_path(workspace))
  end

  it "queues a manual refresh without duplicating an active sync" do
    repository = create(:repository, workspace: workspace, sync_status: "completed")
    post refresh_workspace_repository_path(workspace, repository)

    expect(repository.reload.sync_status).to eq("queued")
    expect(response).to redirect_to(workspace_repository_path(workspace, repository))
  end

  it "does not expose another user's repository" do
    other = create(:repository)
    get workspace_repository_path(workspace, other)

    expect(response).to have_http_status(:not_found)
  end
end
