require "rails_helper"

RSpec.describe "Authentication", type: :request do
  it "renders the sign-in and sign-up pages" do
    get new_session_path
    expect(response).to have_http_status(:ok)

    get new_user_path
    expect(response).to have_http_status(:ok)
  end

  it "creates an account, provisions a personal workspace and signs in" do
    expect {
      post users_path, params: { user: {
        name: "New Person", email_address: "new@example.com",
        password: "forgeboard-secret-123", password_confirmation: "forgeboard-secret-123"
      } }
    }.to change(User, :count).by(1)
      .and change(Workspace, :count).by(1)

    user = User.find_by(email_address: "new@example.com")
    expect(user.personal_workspace).to be_present
    expect(response).to redirect_to(workspace_path(user.personal_workspace))
  end

  it "rejects an invalid sign-up" do
    expect {
      post users_path, params: { user: { name: "", email_address: "bad", password: "short", password_confirmation: "different" } }
    }.not_to change(User, :count)

    expect(response).to have_http_status(:unprocessable_entity)
  end

  it "signs in with valid credentials and rejects invalid ones" do
    user = create(:user)

    post session_path, params: { email_address: user.email_address, password: "forgeboard-test-123" }
    expect(response).to redirect_to(workspace_path(user.personal_workspace))

    delete session_path
    expect(response).to redirect_to(new_session_path)

    post session_path, params: { email_address: user.email_address, password: "wrong" }
    expect(response).to redirect_to(new_session_path)
  end

  it "redirects unauthenticated visitors to sign in" do
    get workspace_path(create(:workspace).slug)
    expect(response).to redirect_to(new_session_path)
  end
end
