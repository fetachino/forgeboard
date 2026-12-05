class GithubOauthController < ApplicationController
  def new
    unless Github::OauthClient.configured?
      redirect_to profile_path, alert: "GitHub OAuth is not configured on this instance. Public repositories can still be added without it."
      return
    end

    state = SecureRandom.hex(24)
    session[:github_oauth_state] = state
    query = URI.encode_www_form(
      client_id: ENV["GITHUB_CLIENT_ID"],
      redirect_uri: github_oauth_callback_url,
      scope: "read:user repo",
      state: state,
      allow_signup: "true"
    )
    redirect_to "https://github.com/login/oauth/authorize?#{query}", allow_other_host: true
  end

  def create
    expected_state = session.delete(:github_oauth_state)
    unless params[:state].present? && expected_state.present? &&
           ActiveSupport::SecurityUtils.secure_compare(params[:state].to_s, expected_state.to_s)
      redirect_to profile_path, alert: "The GitHub authorization response could not be verified. Try connecting again."
      return
    end

    token = Github::OauthClient.new.exchange_code(code: params[:code], redirect_uri: github_oauth_callback_url)
    profile = Github::Client.new(token: token).user
    Current.user.update!(
      github_uid: profile["id"],
      github_login: profile["login"],
      github_token: token,
      github_connected_at: Time.current,
      name: Current.user.name.presence || profile["name"].presence || profile["login"],
      email_address: Current.user.email_address.presence || profile["email"].presence
    )
    redirect_to profile_path, notice: "GitHub connected as @#{profile["login"]}. Private repositories you can access are now available."
  rescue Github::OauthClient::OauthError, Github::Client::Error => error
    redirect_to profile_path, alert: "GitHub could not be connected: #{error.message}"
  end

  def destroy
    Current.user.update!(github_token: nil, github_uid: nil, github_login: nil, github_connected_at: nil)
    redirect_to profile_path, notice: "GitHub disconnected. Existing repositories fall back to the instance token, if one is configured."
  end
end
