module AuthenticationHelpers
  def sign_in(user, password: "forgeboard-test-123")
    post session_path, params: { email_address: user.email_address, password: password }
    expect(response).to redirect_to(workspace_path(user.personal_workspace)) if defined?(response)
    user
  end
end

RSpec.configure do |config|
  config.include AuthenticationHelpers, type: :request
end
