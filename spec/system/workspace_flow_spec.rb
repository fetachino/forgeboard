require "rails_helper"

RSpec.describe "Workspace flow", type: :system do
  let(:user) { create(:user, name: "Ada Lovelace") }
  let(:workspace) { user.personal_workspace }
  let(:repository) { create(:repository, :synced, workspace: workspace, full_name: "rails/solid_queue", name: "solid_queue", owner_login: "rails") }

  before do
    snapshot = create(:repository_snapshot, repository: repository)
    create(:health_assessment, repository: repository, snapshot: snapshot, overall_score: 72, grade: "C", status: "solid")
  end

  it "signs in through the UI, opens the dashboard and drills into evidence" do
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: "forgeboard-test-123"
    click_button "Sign in"

    expect(page).to have_content(/workspace overview/i)
    expect(page).to have_content("72")
    expect(page).to have_link("rails/solid_queue")

    click_link "rails/solid_queue"
    expect(page).to have_content("solid_queue")
    click_link "Full evidence →"
    expect(page).to have_content(/category/i)
  end
end
