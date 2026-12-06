module Webhooks
  class GithubController < ApplicationController
    allow_unauthenticated_access
    skip_forgery_protection
    rate_limit to: 120, within: 1.minute, with: -> { head :too_many_requests }

    MAX_BODY_BYTES = WebhookEvent::MAX_PAYLOAD_BYTES

    def create
      raw_body = request.raw_post.to_s
      return render_error("Payload too large", :payload_too_large) if raw_body.bytesize > MAX_BODY_BYTES

      signature = request.headers["X-Hub-Signature-256"]
      delivery_id = request.headers["X-GitHub-Delivery"].to_s.strip
      event_name = request.headers["X-GitHub-Event"].to_s.strip

      return render_error("Missing GitHub delivery headers", :bad_request) if delivery_id.empty? || event_name.empty?

      payload = JSON.parse(raw_body)
      unless payload.is_a?(Hash)
        return render_error("Webhook payload must be a JSON object", :bad_request)
      end

      full_name = payload.dig("repository", "full_name").to_s.downcase.presence
      repositories = full_name ? Repository.where(full_name: full_name).to_a : []
      secrets = [ ENV["GITHUB_WEBHOOK_SECRET"], *repositories.map(&:webhook_secret) ].compact_blank.uniq

      if secrets.empty?
        return render_error("Webhook verification is not configured", :service_unavailable)
      end

      unless Github::WebhookVerifier.valid?(payload: raw_body, signature: signature, secrets: secrets)
        Rails.logger.warn("[forgeboard] rejected webhook delivery=#{delivery_id} event=#{event_name}: invalid signature")
        return render_error("Invalid signature", :unauthorized)
      end

      if WebhookEvent.exists?(delivery_id: delivery_id)
        return render json: { status: "duplicate" }, status: :ok
      end

      event = WebhookEvent.new(
        repository: repositories.first,
        delivery_id: delivery_id,
        event: event_name,
        action: payload["action"].presence,
        payload: payload,
        signature_valid: true,
        received_at: Time.current,
        status: "pending"
      )

      if repositories.empty?
        event.status = "ignored"
        event.error_message = "Repository #{full_name || "(unknown)"} is not connected to a workspace."
        event.processed_at = Time.current
      end

      if event.payload_oversized?
        return render_error("Payload too large", :payload_too_large)
      end

      event.save!
      repositories.map(&:workspace).uniq.each do |workspace|
        WorkspaceUpdates.broadcast_event(
          workspace,
          title: "#{event_name.tr("_", " ").capitalize} webhook verified",
          detail: "Delivery #{delivery_id} passed signature verification and is queued for processing.",
          provenance: "github",
          at: event.received_at
        )
      end
      ProcessGithubWebhookJob.perform_later(event.id) if event.pending?

      render json: { status: event.pending? ? "accepted" : "ignored" }, status: :accepted
    rescue JSON::ParserError
      render_error("Malformed JSON", :bad_request)
    rescue ActiveRecord::RecordNotUnique
      render json: { status: "duplicate" }, status: :ok
    rescue ActiveRecord::RecordInvalid => error
      Rails.logger.warn("[forgeboard] webhook persistence failed: #{error.record.errors.full_messages.to_sentence}")
      render_error("Webhook could not be recorded", :unprocessable_entity)
    end

    private

      def render_error(message, status)
        render json: { error: message }, status: status
      end
  end
end
