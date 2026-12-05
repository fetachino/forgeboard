require "uri"

module Github
  # Exchanges a GitHub OAuth authorization code for an access token.
  class OauthClient
    TOKEN_ENDPOINT = "https://github.com/login/oauth/access_token"

    class OauthError < StandardError; end

    def self.configured?
      ENV["GITHUB_CLIENT_ID"].present? && ENV["GITHUB_CLIENT_SECRET"].present?
    end

    def initialize(client_id: ENV["GITHUB_CLIENT_ID"],
                   client_secret: ENV["GITHUB_CLIENT_SECRET"],
                   connection: nil)
      @client_id = client_id
      @client_secret = client_secret
      @connection = connection || Faraday.new
    end

    def configured?
      @client_id.present? && @client_secret.present?
    end

    def exchange_code(code:, redirect_uri:)
      raise OauthError, "GitHub OAuth is not configured." unless configured?
      raise OauthError, "Missing authorization code." if code.blank?

      response = @connection.post(TOKEN_ENDPOINT) do |request|
        request.headers["Accept"] = "application/json"
        request.body = URI.encode_www_form(
          client_id: @client_id,
          client_secret: @client_secret,
          code: code,
          redirect_uri: redirect_uri
        )
      end

      body = parse(response.body)
      if body["error"].present?
        raise OauthError, body["error_description"].presence || body["error"]
      end

      token = body["access_token"]
      raise OauthError, "GitHub did not return an access token." if token.blank?

      token
    rescue Faraday::Error => error
      raise OauthError, "Could not reach GitHub to exchange the authorization code (#{error.class.name.demodulize})."
    end

    private

      def parse(body)
        case body
        when Hash then body
        when String then JSON.parse(body)
        else {}
        end
      rescue JSON::ParserError
        {}
      end
  end
end
