require "base64"

module Github
  # A small, dependency-light wrapper around the GitHub REST API.
  #
  # Every response's rate-limit headers are captured so callers can explain
  # throttling without guessing. Errors are translated into a small hierarchy
  # that jobs and controllers can act on.
  class Client
    BASE_URL = "https://api.github.com"
    OPEN_TIMEOUT = 5
    TIMEOUT = 20

    DEFAULT_HEADERS = {
      "Accept" => "application/vnd.github+json",
      "X-GitHub-Api-Version" => "2022-11-28",
      "User-Agent" => "Forgeboard (repository intelligence)"
    }.freeze

    class Error < StandardError
      attr_reader :status, :details

      def initialize(message = nil, status: nil, details: nil)
        super(message.presence || "GitHub request failed")
        @status = status
        @details = details
      end
    end

    class NotFound < Error; end
    class Unauthorized < Error; end
    class Forbidden < Error; end
    class ServerError < Error; end
    class NetworkError < Error; end

    class RateLimited < Forbidden
      attr_reader :resets_at

      def initialize(message = nil, status: 403, resets_at: nil, details: nil)
        super(message, status: status, details: details)
        @resets_at = resets_at
      end
    end

    Page = Struct.new(:items, :pages_fetched, :complete, :truncated, :total_items, keyword_init: true) do
      def metadata
        {
          "items" => total_items,
          "pages_fetched" => pages_fetched,
          "complete" => complete,
          "truncated" => truncated
        }
      end
    end

    MAX_PAGES = 6
    MAX_ITEMS = 500
    PER_PAGE = 100

    attr_reader :rate_limit

    def initialize(token: nil, connection: nil)
      @token = token.presence
      @connection = connection || build_connection
      @rate_limit = nil
    end

    def authenticated?
      @token.present?
    end

    def repository(full_name)
      get("/repos/#{checked_full_name(full_name)}")
    end

    def releases(full_name, per_page: 10)
      get("/repos/#{checked_full_name(full_name)}/releases", per_page: per_page)
    end

    def commits(full_name, sha: nil, per_page: 30)
      params = { per_page: per_page }
      params[:sha] = sha if sha.present?
      get("/repos/#{checked_full_name(full_name)}/commits", params)
    end

    def pull_requests(full_name, state: "open", per_page: 20)
      get("/repos/#{checked_full_name(full_name)}/pulls", state: state, per_page: per_page)
    end

    def issues(full_name, state: "open", per_page: 10)
      get("/repos/#{checked_full_name(full_name)}/issues", state: state, per_page: per_page)
    end

    def workflows(full_name, per_page: 20)
      get("/repos/#{checked_full_name(full_name)}/actions/workflows", per_page: per_page)
    end

    def workflow_runs(full_name, per_page: 30)
      get("/repos/#{checked_full_name(full_name)}/actions/runs", per_page: per_page)
    end

    # Cursor-free REST pagination. GitHub exposes the next page through the
    # Link header; Forgeboard follows it until the collection ends or a bounded
    # window is reached, and reports which of those happened.
    def commits_page(full_name, sha: nil, per_page: PER_PAGE, max_pages: 2)
      params = { sha: sha, per_page: per_page }
      paginate("/repos/#{checked_full_name(full_name)}/commits", params, max_pages: max_pages)
    end

    def releases_page(full_name, per_page: PER_PAGE, max_pages: 2)
      paginate("/repos/#{checked_full_name(full_name)}/releases", { per_page: per_page }, max_pages: max_pages)
    end

    def pull_requests_page(full_name, state: "open", per_page: PER_PAGE, max_pages: 2)
      paginate("/repos/#{checked_full_name(full_name)}/pulls", { state: state, per_page: per_page }, max_pages: max_pages)
    end

    def workflow_runs_page(full_name, per_page: PER_PAGE, max_pages: 2)
      data = paginate("/repos/#{checked_full_name(full_name)}/actions/runs",
                      { per_page: per_page }, max_pages: max_pages, collection_key: "workflow_runs")
      data
    end

    def workflows_page(full_name, per_page: PER_PAGE, max_pages: 1)
      paginate("/repos/#{checked_full_name(full_name)}/actions/workflows",
               { per_page: per_page }, max_pages: max_pages, collection_key: "workflows")
    end

    def tree(full_name, ref:, recursive: true)
      data = get("/repos/#{checked_full_name(full_name)}/git/trees/#{encode_segment(ref)}",
                 recursive: recursive ? "1" : nil)
      {
        "entries" => data.is_a?(Hash) ? Array(data["tree"]) : [],
        "truncated" => data.is_a?(Hash) ? data["truncated"] == true : false
      }
    end

    def contents(full_name, path)
      get("/repos/#{checked_full_name(full_name)}/contents/#{encode_path(path)}")
    end

    # Returns the decoded UTF-8 text of a repository file, or nil when GitHub
    # reports the file does not exist.
    def file_text(full_name, path)
      data = contents(full_name, path)
      return nil unless data.is_a?(Hash) && data["content"].present?

      raw = if data["encoding"] == "base64"
        Base64.decode64(data["content"])
      else
        data["content"]
      end
      text = raw.dup.force_encoding("UTF-8")
      text.valid_encoding? ? text : text.scrub
    rescue NotFound
      nil
    end

    def search_issue_count(full_name, type: "issue")
      query = "repo:#{checked_full_name(full_name)} is:#{type} is:open"
      data = get("/search/issues", q: query, per_page: 1)
      data.is_a?(Hash) ? data["total_count"] : nil
    end

    # Returns true when vulnerability alerts are enabled, false when GitHub
    # reports they are disabled, and nil when the token cannot see the setting.
    def vulnerability_alerts_enabled(full_name)
      response = raw_get("/repos/#{checked_full_name(full_name)}/vulnerability-alerts")
      case response.status
      when 204, 200 then true
      when 404 then false
      else nil
      end
    rescue Error
      nil
    end

    def user
      get("/user")
    end

    def user_emails
      get("/user/emails")
    end

    private

      def paginate(path, params, max_pages:, collection_key: nil)
        page = 1
        pages_fetched = 0
        items = []
        complete = false
        truncated = false

        loop do
          response = raw_get(path, params.merge(page: page, per_page: params[:per_page] || PER_PAGE))
          body = handle(response)
          page_items = if collection_key
            body.is_a?(Hash) ? Array(body[collection_key]) : []
          else
            body.is_a?(Array) ? body : Array(body)
          end
          items.concat(page_items)
          pages_fetched += 1
          complete = !next_page?(response.headers)
          break if complete || pages_fetched >= max_pages || items.size >= MAX_ITEMS

          page += 1
        end

        if items.size > MAX_ITEMS
          items = items.first(MAX_ITEMS)
          truncated = true
        end
        truncated ||= !complete

        Page.new(
          items: items,
          pages_fetched: pages_fetched,
          complete: complete,
          truncated: truncated,
          total_items: items.size
        )
      rescue Faraday::TimeoutError, Faraday::ConnectionFailed, Faraday::SSLError => error
        raise NetworkError.new(
          "GitHub could not be reached (#{error.class.name.demodulize}).",
          details: error.message
        )
      end

      def next_page?(headers)
        link = headers["link"].to_s
        link.split(",").any? { |part| part.match?(/rel="?next"?/) }
      end

      def build_connection
        Faraday.new(url: BASE_URL) do |connection|
          connection.response :json, content_type: /\bjson$/
          connection.headers.merge!(DEFAULT_HEADERS)
          connection.headers["Authorization"] = "Bearer #{@token}" if @token.present?
          connection.options.timeout = TIMEOUT
          connection.options.open_timeout = OPEN_TIMEOUT
        end
      end

      def get(path, params = {})
        response = raw_get(path, params)
        handle(response)
      rescue Faraday::TimeoutError, Faraday::ConnectionFailed, Faraday::SSLError => error
        raise NetworkError.new(
          "GitHub could not be reached (#{error.class.name.demodulize}).",
          details: error.message
        )
      end

      def raw_get(path, params = {})
        @connection.get(path) do |request|
          request.params.update(params.compact.transform_keys(&:to_s)) if params.present?
        end
      end

      def handle(response)
        capture_rate_limit(response.headers)
        body = parse_body(response.body)

        case response.status
        when 200..299
          body
        when 304
          nil
        when 401
          raise Unauthorized.new(message_from(body, "GitHub rejected the access token (401)."), status: 401)
        when 403, 429
          if rate_limited?(response, body)
            raise RateLimited.new(
              "GitHub API rate limit exceeded. Try again after the reset time.",
              status: response.status,
              details: message_from(body, "rate limit"),
              resets_at: rate_limit_reset(response.headers)
            )
          end

          raise Forbidden.new(message_from(body, "GitHub denied access (403)."), status: response.status)
        when 404
          raise NotFound.new(message_from(body, "The repository or resource was not found on GitHub."), status: 404)
        when 500..599
          raise ServerError.new(message_from(body, "GitHub returned a server error (#{response.status})."),
                                status: response.status)
        else
          raise Error.new(message_from(body, "GitHub returned HTTP #{response.status}."), status: response.status)
        end
      end

      def parse_body(body)
        case body
        when Hash, Array then body
        when String
          return nil if body.empty?

          JSON.parse(body)
        end
      rescue JSON::ParserError
        body
      end

      def message_from(body, fallback)
        body.is_a?(Hash) ? body["message"].presence || fallback : fallback
      end

      def rate_limited?(response, body)
        return true if response.status == 429
        return true if response.headers["x-ratelimit-remaining"].to_s == "0"

        message_from(body, "").to_s.match?(/rate limit/i)
      end

      def rate_limit_reset(headers)
        reset = headers["x-ratelimit-reset"]
        return nil if reset.blank?

        Time.at(reset.to_i).utc
      rescue ArgumentError, TypeError
        nil
      end

      def capture_rate_limit(headers)
        remaining = headers["x-ratelimit-remaining"]
        return if remaining.nil?

        resource = headers["x-ratelimit-resource"].presence || "core"
        return unless resource == "core"

        @rate_limit = {
          limit: headers["x-ratelimit-limit"]&.to_i,
          remaining: remaining.to_i,
          reset_at: rate_limit_reset(headers),
          resource: resource
        }
      end

      def checked_full_name(full_name)
        value = full_name.to_s
        raise ArgumentError, "Invalid repository name" unless value.match?(%r{\A[a-zA-Z0-9_.-]+/[a-zA-Z0-9_.-]+\z})

        value
      end

      def encode_segment(segment)
        ERB::Util.url_encode(segment.to_s)
      end

      def encode_path(path)
        path.to_s.split("/").reject(&:blank?).map { |segment| ERB::Util.url_encode(segment) }.join("/")
      end
  end
end
