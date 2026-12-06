require "rails_helper"

RSpec.describe "Security reviews", type: :request do
  let(:user) { create(:user) }
  let(:workspace) { user.personal_workspace }

  before { sign_in(user) }

  it "renders the stored public review and its provenance" do
    repository = create(:repository, :synced, workspace: workspace, full_name: "acme/widgets")
    review = {
      "version" => "1.0.0",
      "checked_at" => Time.current.iso8601,
      "status" => "attention",
      "score" => 62,
      "grade" => "D",
      "summary" => "1 advisory match: 1 high.",
      "packages_scanned" => 12,
      "parsed_files" => [ "Gemfile.lock" ],
      "skipped_files" => [],
      "vulnerabilities" => [ {
        "id" => "GHSA-test",
        "summary" => "A test advisory",
        "severity" => "high",
        "package" => "rack",
        "version" => "3.2.1",
        "manifest" => "Gemfile.lock",
        "url" => "https://osv.dev/vulnerability/GHSA-test"
      } ],
      "severity_counts" => { "high" => 1 },
      "workflow" => { "status" => "passed", "detail" => "Reviewed 1 workflow.", "files_reviewed" => 1, "findings" => [] },
      "checks" => [ { "key" => "dependency_advisories", "label" => "Known dependency advisories", "status" => "failed", "detail" => "1 high advisory." } ],
      "vulnerability_alerts" => { "visible" => false, "enabled" => nil },
      "osv_errors" => [],
      "scope" => "Public lockfiles and workflows."
    }
    create(:repository_snapshot, repository: repository,
      payload: SpecPayloads.complete("security_review" => review))

    get workspace_repository_security_review_path(workspace, repository)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("GHSA-test")
    expect(response.body).to include("Known dependency advisories")
    expect(response.body).to include("OSV.dev")
    expect(response.body).to include("Not visible to token")
  end

  it "does not expose another workspace's review" do
    other = create(:repository)
    get workspace_repository_security_review_path(workspace, other)

    expect(response).to have_http_status(:not_found)
  end
end
