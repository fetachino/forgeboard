require "rails_helper"

RSpec.describe "GitHub webhooks", type: :request do
  let(:repository) { create(:repository, full_name: "acme/widgets", webhook_secret: "webhook-secret") }
  let(:payload) do
    {
      "action" => "opened",
      "repository" => { "full_name" => repository.full_name },
      "pull_request" => { "number" => 8, "title" => "A change", "state" => "open" }
    }
  end
  let(:body) { payload.to_json }
  let(:headers) { { "CONTENT_TYPE" => "application/json", "X-GitHub-Event" => "pull_request", "X-GitHub-Delivery" => "delivery-1" } }

  it "accepts a correctly signed delivery and enqueues processing" do
    signed = headers.merge("X-Hub-Signature-256" => Github::WebhookVerifier.signature_for(body, "webhook-secret"))

    expect {
      post github_webhook_path, params: body, headers: signed
    }.to change(WebhookEvent, :count).by(1).and have_enqueued_job(ProcessGithubWebhookJob)

    expect(response).to have_http_status(:accepted)
    expect(WebhookEvent.last.repository).to eq(repository)
    expect(WebhookEvent.last.signature_valid).to be(true)
  end

  it "rejects an invalid signature without recording an event" do
    expect {
      post github_webhook_path, params: body, headers: headers.merge("X-Hub-Signature-256" => "sha256=deadbeef")
    }.not_to change(WebhookEvent, :count)

    expect(response).to have_http_status(:unauthorized)
  end

  it "deduplicates retried deliveries" do
    signed = headers.merge("X-Hub-Signature-256" => Github::WebhookVerifier.signature_for(body, "webhook-secret"))
    post github_webhook_path, params: body, headers: signed
    clear_enqueued_jobs

    expect {
      post github_webhook_path, params: body, headers: signed
    }.not_to change(WebhookEvent, :count)

    expect(response).to have_http_status(:ok)
  end

  it "records deliveries for repositories that are not connected when a global secret verifies them" do
    previous_secret = ENV["GITHUB_WEBHOOK_SECRET"]
    ENV["GITHUB_WEBHOOK_SECRET"] = "webhook-secret"
    unknown = payload.merge("repository" => { "full_name" => "unknown/repository" })
    unknown_body = unknown.to_json
    signed = headers.merge(
      "X-Hub-Signature-256" => Github::WebhookVerifier.signature_for(unknown_body, "webhook-secret")
    )

    expect {
      post github_webhook_path, params: unknown_body, headers: signed
    }.to change(WebhookEvent, :count).by(1)

    expect(WebhookEvent.last).to be_ignored
    expect(response).to have_http_status(:accepted)
  ensure
    ENV["GITHUB_WEBHOOK_SECRET"] = previous_secret
  end
end
