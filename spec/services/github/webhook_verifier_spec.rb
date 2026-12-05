require "rails_helper"

RSpec.describe Github::WebhookVerifier do
  let(:payload) { '{"action":"opened"}' }
  let(:secret) { "test-webhook-secret" }

  it "accepts a matching sha256 signature" do
    signature = described_class.signature_for(payload, secret)

    expect(described_class.valid?(payload: payload, signature: signature, secrets: [ secret ])).to be(true)
  end

  it "rejects a missing, malformed or non-matching signature" do
    signature = described_class.signature_for(payload, secret)

    expect(described_class.valid?(payload: payload, signature: nil, secrets: [ secret ])).to be(false)
    expect(described_class.valid?(payload: payload, signature: "sha256=deadbeef", secrets: [ secret ])).to be(false)
    expect(described_class.valid?(payload: payload, signature: signature, secrets: [ "wrong" ])).to be(false)
  end

  it "accepts any configured secret without leaking which one matched" do
    signature = described_class.signature_for(payload, "second")

    expect(described_class.valid?(payload: payload, signature: signature, secrets: [ secret, "second" ])).to be(true)
  end
end
