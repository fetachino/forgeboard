require "rails_helper"

RSpec.describe "Workspace settings", type: :request do
  let(:user) { create(:user) }
  let(:workspace) { user.personal_workspace }

  before { sign_in(user) }

  it "renders operations, sandbox controls and queue health" do
    create(:repository, workspace: workspace)

    get workspace_settings_path(workspace)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Background processing")
    expect(response.body).to include("Pending jobs")
    expect(response.body).to include("Isolated execution policy")
  end
end
