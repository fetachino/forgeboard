require "rails_helper"

RSpec.describe SecurityAudit::DependencyScanner do
  it "parses pinned Ruby, npm, Python and Go versions" do
    files = {
      "Gemfile.lock" => "GEM\n  remote: https://rubygems.org/\n  specs:\n    rails (8.1.0)\n    rack (3.2.1)\n",
      "package-lock.json" => {
        "lockfileVersion" => 3,
        "packages" => {
          "" => { "name" => "app" },
          "node_modules/lodash" => { "version" => "4.17.21" },
          "node_modules/@scope/pkg" => { "version" => "1.2.3" }
        }
      }.to_json,
      "poetry.lock" => "[[package]]\nname = \"requests\"\nversion = \"2.32.3\"\n",
      "go.sum" => "github.com/acme/lib v1.2.3 h1:abc=\ngithub.com/acme/lib v1.2.3/go.mod h1:def=\n"
    }

    result = described_class.new(file_texts: files).call

    expect(result.parsed_files).to contain_exactly("Gemfile.lock", "package-lock.json", "poetry.lock", "go.sum")
    expect(result.packages.map { |package| [ package.ecosystem, package.name, package.version ] }).to include(
      [ "RubyGems", "rails", "8.1.0" ],
      [ "npm", "lodash", "4.17.21" ],
      [ "npm", "@scope/pkg", "1.2.3" ],
      [ "PyPI", "requests", "2.32.3" ],
      [ "Go", "github.com/acme/lib", "1.2.3" ]
    )
    expect(result.packages.size).to eq(6)
  end

  it "reports unsupported files instead of guessing" do
    result = described_class.new(file_texts: { "deno.lock" => "{}", "Gemfile.lock" => "" }).call

    expect(result.packages).to be_empty
    expect(result.skipped_files).to contain_exactly("deno.lock", "Gemfile.lock")
  end
end
