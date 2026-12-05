require "rails_helper"

RSpec.describe "Workspaces", type: :request do
  let(:owner) { create(:user) }
  let(:workspace) { owner.personal_workspace }
  let(:member) { create(:user) }

  before { sign_in(owner) }

  it "shows the dashboard with score aggregates" do
    repository = create(:repository, workspace: workspace)
    snapshot = create(:repository_snapshot, repository: repository)
    create(:health_assessment, repository: repository, snapshot: snapshot, overall_score: 81)

    get workspace_path(workspace)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("81")
  end

  it "shows the comparison view" do
    create(:repository, workspace: workspace)
    get workspace_comparison_path(workspace)

    expect(response).to have_http_status(:ok)
  end

  it "lets an owner rename the workspace" do
    patch workspace_settings_path(workspace), params: { workspace: { name: "Renamed Workspace" } }

    expect(workspace.reload.name).to eq("Renamed Workspace")
    expect(response).to redirect_to(workspace_settings_path(workspace))
  end

  it "prevents a non-owner from changing settings" do
    create(:membership, workspace: workspace, user: member, role: "member")
    delete session_path
    sign_in(member)

    patch workspace_settings_path(workspace), params: { workspace: { name: "Hijacked" } }

    expect(response).to redirect_to(workspace_path(workspace))
    expect(workspace.reload.name).not_to eq("Hijacked")
  end

  it "generates a per-workspace webhook secret and displays it once" do
    repository = create(:repository, workspace: workspace)

    post workspace_regenerate_webhook_secret_path(workspace)

    expect(repository.reload.webhook_secret).to be_present
    expect(flash[:webhook_secret]).to eq(repository.webhook_secret)
    expect(response).to redirect_to(workspace_settings_path(workspace))
  end

  it "updates the profile and requires the current password for a password change" do
    patch profile_path, params: { user: { name: "Ada Byron", email_address: owner.email_address } }
    expect(owner.reload.name).to eq("Ada Byron")

    patch profile_path, params: { user: {
      name: "Ada Byron", email_address: owner.email_address,
      password: "new-password-123", password_confirmation: "new-password-123",
      current_password: "wrong-password"
    } }

    expect(response).to redirect_to(profile_path)
    expect(flash[:alert]).to match(/current password/i)
  end
end
