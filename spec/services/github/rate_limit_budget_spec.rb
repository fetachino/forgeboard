require "rails_helper"

RSpec.describe Github::RateLimitBudget do
  let(:store) { ActiveSupport::Cache::MemoryStore.new }

  before do
    allow(Rails).to receive(:cache).and_return(store)
    described_class.observe(
      limit: 5_000,
      remaining: 2,
      reset_at: 90.seconds.from_now,
      resource: "core"
    )
  end

  it "reports the last observed budget with its age" do
    status = described_class.status

    expect(status["remaining"]).to eq(2)
    expect(status["limit"]).to eq(5_000)
    expect(status["observed_at"]).to be_present
  end

  it "defers work until the reset when the budget is reserved" do
    expect(described_class.exhausted?).to be(true)
    expect(described_class.wait_seconds).to be_between(1, 90)
  end

  it "does not defer when the budget is above the threshold" do
    described_class.observe(limit: 5_000, remaining: 500, reset_at: 1.minute.from_now)

    expect(described_class.exhausted?).to be(false)
    expect(described_class.wait_seconds).to eq(0)
  end
end
