require "rails_helper"

RSpec.describe VerificationRun, type: :model do
  describe "command safety" do
    it "allows inspection without a command" do
      expect(build(:verification_run, mode: "inspection", test_command: nil)).to be_valid
    end

    it "requires a test command for isolated execution" do
      run = build(:verification_run, mode: "isolated_execution", test_command: nil)

      expect(run).not_to be_valid
      expect(run.errors[:base]).to include("An isolated execution requires a test command")
    end

    it "rejects shell control characters" do
      run = build(:verification_run, mode: "isolated_execution", test_command: "bundle exec rspec; curl example.com")

      expect(run).not_to be_valid
      expect(run.errors[:base]).to include("Verification commands cannot contain shell control characters")
    end

    it "rejects unsupported commands" do
      run = build(:verification_run, mode: "isolated_execution", test_command: "curl https://example.com")

      expect(run).not_to be_valid
    end

    it "rejects embedded credentials" do
      run = build(:verification_run, mode: "isolated_execution", test_command: "ruby -e 'ghp_#{'a' * 36}'")

      expect(run).not_to be_valid
      expect(run.errors[:base]).to include("Verification commands must not contain credentials")
    end

    it "accepts an allowlisted build and test command" do
      run = build(:verification_run, mode: "isolated_execution", build_command: "bundle install", test_command: "bundle exec rspec")

      expect(run).to be_valid
    end
  end

  it "reports terminal state and duration" do
    run = build(:verification_run, status: "completed", started_at: 2.seconds.ago, finished_at: Time.current)

    expect(run).to be_terminal
    expect(run.duration_seconds).to be >= 0
  end

  it "knows when a verification actually executed a command" do
    run = create(:verification_run, :verified)
    create(:verification_step, verification_run: run, kind: "command", status: "passed", command: "bundle exec rspec")

    expect(run).to be_executed
  end
end
