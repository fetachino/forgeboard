module Github
  # Constant-time HMAC-SHA256 verification for GitHub webhook deliveries.
  class WebhookVerifier
    PREFIX = "sha256=".freeze

    def self.signature_for(payload, secret)
      "#{PREFIX}#{OpenSSL::HMAC.hexdigest("SHA256", secret, payload)}"
    end

    def self.valid?(payload:, signature:, secrets:)
      candidate = signature.to_s.strip
      return false if candidate.empty?

      Array(secrets).compact_blank.any? do |secret|
        ActiveSupport::SecurityUtils.secure_compare(signature_for(payload, secret), candidate)
      end
    end
  end
end
