module Reproducibility
  # Removes credential-shaped strings from captured command output before it is
  # persisted or displayed. Redaction is best effort; execution never receives
  # application secrets in the first place.
  module Redaction
    PATTERNS = [
      /(?:gh[pousr]_[A-Za-z0-9]{20,})/,
      /(?:github_pat_[A-Za-z0-9_]{20,})/,
      /(?:AKIA[0-9A-Z]{16})/,
      /(?i)(authorization:\s*bearer\s+)\S+/,
      /(?i)([?&](?:token|access_token|api_key|key|signature)=)[^&\s]+/
    ].freeze

    module_function

    def call(text)
      PATTERNS.reduce(text.to_s) do |result, pattern|
        result.gsub(pattern) { "[REDACTED]" }
      end
    end
  end
end
