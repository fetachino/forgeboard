module Github
  # Cross-process view of the REST rate-limit budget. GitHub reports the
  # remaining allowance on every response; Solid Cache keeps the newest
  # observation so a worker can defer a sync instead of burning its retries.
  class RateLimitBudget
    CACHE_KEY = "github:rate-limit-budget"
    DEFAULT_THRESHOLD = 5

    class << self
      def observe(rate_limit)
        return if rate_limit.blank?

        resource = rate_limit["resource"] || rate_limit[:resource]
        return if resource.present? && resource != "core"

        Rails.cache.write(
          CACHE_KEY,
          rate_limit.stringify_keys.merge("observed_at" => Time.current.utc.iso8601),
          expires_in: 2.hours
        )
      rescue StandardError => error
        Rails.logger.warn("[forgeboard] could not cache GitHub rate limit: #{error.message}")
      end

      def status
        Rails.cache.read(CACHE_KEY) || {}
      rescue StandardError
        {}
      end

      def wait_seconds(threshold: nil)
        data = status
        remaining = data["remaining"]
        return 0 if remaining.nil? || remaining.to_i > (threshold || configured_threshold)

        reset_at = parse_time(data["reset_at"])
        return 0 if reset_at.nil?

        [ (reset_at - Time.current).ceil, 0 ].max
      end

      def exhausted?(threshold: nil)
        remaining = status["remaining"]
        remaining.present? && remaining.to_i <= (threshold || configured_threshold)
      end

      def configured_threshold
        ENV.fetch("FORGEBOARD_GITHUB_MIN_REMAINING", DEFAULT_THRESHOLD).to_i.clamp(0, 500)
      end

      private

      def parse_time(value)
        return value if value.is_a?(Time)

        Time.zone.parse(value.to_s)
      rescue ArgumentError, TypeError
        nil
      end
    end
  end
end
