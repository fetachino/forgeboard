require "rails_helper"

RSpec.describe "Verification runs", type: :request do
  let(:user) { create(:user) }
  let(:workspace) { user.personal_workspace }
  let(:repository) { create(:repository, :synced, workspace: workspace) }

  before do
    create(:repository_snapshot, repository: repository)
    sign_in(user)
  end

  it "shows the verification workspace and its honest sandbox availability" do
    get workspace_repository_verification_runs_path(workspace, repository)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Inspection")
    expect(response.body).to include("Isolated execution")
  end

  it "queues an inspection run without executing repository code" do
    expect {
      post workspace_repository_verification_runs_path(workspace, repository),
           params: { verification_run: { mode: "inspection" } }
    }.to change(VerificationRun, :count).by(1).and have_enqueued_job(ReproducibilityVerificationJob)

    run = repository.verification_runs.last
    expect(run.mode).to eq("inspection")
    expect(run.status).to eq("queued")
    expect(response).to redirect_to(workspace_repository_verification_run_path(workspace, repository, run))
  end

  it "rejects isolated execution without a test command" do
    post workspace_repository_verification_runs_path(workspace, repository),
         params: { verification_run: { mode: "isolated_execution", build_command: "bundle install" } }

    expect(response).to have_http_status(:unprocessable_entity)
    expect(repository.verification_runs.count).to eq(0)
  end

  it "shows a completed run with its steps" do
    run = create(:verification_run, repository: repository, status: "completed", outcome: "inspection_only")
    create(:verification_step, verification_run: run, name: "Lockfile", kind: "inspection", status: "passed")

    get workspace_repository_verification_run_path(workspace, repository, run)
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Lockfile")
  end
end
