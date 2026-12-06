require "digest"
require "json"

module SecurityAudit
  # Public OSV.dev client. Unlike GitHub's vulnerability-alert endpoint, this
  # works without a token and can therefore produce the same supply-chain
  # evidence for every public repository.
  class OsvClient
    BASE_URL = "https://api.osv.dev"
    MAX_PACKAGES = 150
    MAX_DETAILS = 25
    SEVERITY_RANK = { "critical" => 0, "high" => 1, "medium" => 2, "low" => 3, "unknown" => 4 }.freeze
    # Lockfiles pin platform-specific gems such as "nokogiri (1.18.3-arm64-darwin)".
    # OSV resolves those through their versionless gem, so ask both ways.
    PLATFORM_VERSION = /\A(.+?)-(?:[a-z0-9]+(?:[_-][a-z0-9]+)*)\z/

    class Error < StandardError; end

    Package = Struct.new(:ecosystem, :name, :version, :path, :original_name, keyword_init: true) do
      def key
        [ ecosystem, name, version ]
      end

      def query
        { "package" => { "name" => name, "ecosystem" => ecosystem }, "version" => version }
      end
    end

    Result = Struct.new(:vulnerabilities, :queried, :errors, :cached, keyword_init: true)

    def initialize(connection: nil)
      @connection = connection || Faraday.new(url: BASE_URL) do |f|
        f.request :json
        f.response :json, content_type: /\bjson$/
        f.headers["User-Agent"] = "Forgeboard (security review)"
        f.options.timeout = 20
        f.options.open_timeout = 5
      end
    end

    def query(packages)
      packages = Array(packages).first(MAX_PACKAGES)
      return Result.new(vulnerabilities: [], queried: 0, errors: [], cached: false) if packages.empty?

      key = "osv:query:#{Digest::SHA256.hexdigest(packages.map(&:key).inspect)}"
      cached = Rails.cache.read(key)
      return Result.new(**cached.symbolize_keys, cached: true) if cached

      results = packages.each_slice(100).flat_map { |batch| query_batch(batch) }
      results += query_platform_aliases(packages, results.compact)
      # One advisory can match several installed versions; report it once per
      # identity while keeping the highest-severity affected instance first.
      vulnerabilities = results.compact
        .uniq { |item| [ item["id"], item["package"], item["ecosystem"] ] }
        .sort_by { |item| SEVERITY_RANK.fetch(item["severity"].to_s, 4) }
      vulnerabilities = enrich(vulnerabilities)
      payload = { vulnerabilities: vulnerabilities, queried: packages.size, errors: [] }
      Rails.cache.write(key, payload, expires_in: 6.hours) if payload[:errors].empty?
      Result.new(**payload, cached: false)
    rescue Faraday::Error, JSON::ParserError, Error => error
      Result.new(vulnerabilities: [], queried: packages.size, errors: [ error.message ], cached: false)
    end

    private

      def query_batch(packages)
        response = @connection.post("/v1/querybatch") do |request|
          request.body = { "queries" => packages.map(&:query) }
        end
        raise Error, "OSV returned HTTP #{response.status}" unless response.success?

        body = response.body
        results = body.is_a?(Hash) ? Array(body["results"]) : []
        results.each_with_index.flat_map do |result, index|
          package = packages[index]
          next [] if package.nil? || !result.is_a?(Hash)

          Array(result["vulns"]).map do |vulnerability|
            vulnerability.stringify_keys.merge(
              "package" => package.name,
              "ecosystem" => package.ecosystem,
              "version" => package.version,
              "manifest" => package.path
            )
          end
        end
      end

      # Retries every package whose exact version matched nothing, using the
      # platform-free name. Results are attributed to the pinned version and
      # manifest so the evidence still points at the lockfile entry.
      def query_platform_aliases(packages, results)
        matched = results.map { |item| item["package"] }.to_set
        retry_packages = packages.filter_map do |package|
          next if matched.include?(package.name)
          next unless package.ecosystem.in?(%w[RubyGems npm Packagist])

          name = package.name.sub(PLATFORM_VERSION, "\1")
          next if name.blank? || name == package.name

          Package.new(ecosystem: package.ecosystem, name: name, version: package.version, path: package.path,
                      original_name: package.name)
        end
        return [] if retry_packages.empty?

        retry_packages.each_slice(100).flat_map do |batch|
          query_batch(batch).each { |item| item["package"] = batch.find { |pkg| pkg.name == item["package"] }&.original_name || item["package"] }
        end
      end

      def enrich(vulnerabilities)
        vulnerabilities.first(MAX_DETAILS).map do |vulnerability|
          details = fetch_details(vulnerability["id"])
          vulnerability.merge(
            "summary" => details["summary"].presence || "Known vulnerability #{vulnerability["id"]}.",
            "severity" => severity_for(details),
            "aliases" => Array(details["aliases"]),
            "published" => details["published"],
            "url" => "https://osv.dev/vulnerability/#{ERB::Util.url_encode(vulnerability["id"].to_s)}"
          )
        rescue Faraday::Error, JSON::ParserError, Error
          vulnerability.merge(
            "summary" => "Known vulnerability #{vulnerability["id"]}.",
            "severity" => "unknown",
            "aliases" => [],
            "url" => "https://osv.dev/vulnerability/#{ERB::Util.url_encode(vulnerability["id"].to_s)}"
          )
        end
      end

      def fetch_details(id)
        response = @connection.get("/v1/vulns/#{ERB::Util.url_encode(id.to_s)}")
        return {} unless response.success?

        response.body.is_a?(Hash) ? response.body : {}
      end

      def severity_for(details)
        database = details["database_specific"]
        return normalize_severity(database["severity"]) if database.is_a?(Hash) && database["severity"].present?

        Array(details["affected"]).each do |affected|
          nested = affected.is_a?(Hash) ? affected["database_specific"] : nil
          return normalize_severity(nested["severity"]) if nested.is_a?(Hash) && nested["severity"].present?
        end

        # OSV often carries only a CVSS vector. CVSS base scores are not
        # present, so do not invent a severity label from the vector.
        "unknown"
      end

      def normalize_severity(value)
        severity = value.to_s.downcase
        severity = "medium" if severity == "moderate"
        severity = "high" if severity == "important"
        %w[critical high medium low unknown].include?(severity) ? severity : "unknown"
      end
  end
end
