require "rails_helper"

RSpec.describe Reproducibility::Sandbox do
  let(:repository) { create(:repository, :synced, full_name: "acme/widgets") }

  around do |example|
    previous = ENV.to_h.slice("FORGEBOARD_REPRO_READ_ONLY", "FORGEBOARD_REPRO_RUNTIME", "FORGEBOARD_REPRO_REQUIRE_STRONG_ISOLATION")
    example.run
  ensure
    %w[FORGEBOARD_REPRO_READ_ONLY FORGEBOARD_REPRO_RUNTIME FORGEBOARD_REPRO_REQUIRE_STRONG_ISOLATION].each do |key|
      previous.key?(key) ? ENV[key] = previous[key] : ENV.delete(key)
    end
  end

  it "builds a read-only, unprivileged container command" do
    command = described_class.new(docker_bin: "docker").docker_command(
      workdir: "/tmp/checkout",
      command: "bundle exec rspec",
      name: "forgeboard-test"
    )

    expect(command).to include("--read-only", "--cap-drop", "ALL", "--security-opt", "no-new-privileges:true")
    expect(command).to include("--user", "1000:1000")
    expect(command.each_cons(2).to_a).to include([ "--network", "none" ])
    expect(command.join(" ")).not_to include("/var/run/docker.sock")
  end

  it "records the controls in an attestation" do
    attestation = described_class.new.attestation

    expect(attestation).to include(
      "root_filesystem" => "read-only",
      "capabilities" => "all dropped",
      "no_new_privileges" => true,
      "network" => "none",
      "strong_isolation" => false
    )
  end
end
