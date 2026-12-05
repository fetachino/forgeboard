module Testing
  # Combines detected test files, configuration and CI commands into a single
  # evidence object. Detection is not verification: only an isolated execution
  # can mark tests as verified.
  class Evidence
    FRAMEWORK_DEFAULT_COMMANDS = {
      "RSpec" => "bundle exec rspec",
      "Minitest" => "bin/rails test",
      "Jest" => "npm test",
      "Vitest" => "npm test",
      "JavaScript test runner" => "npm test",
      "pytest" => "pytest",
      "Go testing" => "go test ./...",
      "Cargo test" => "cargo test",
      "ExUnit" => "mix test",
      "PHPUnit" => "vendor/bin/phpunit",
      ".NET test" => "dotnet test",
      "Unknown" => nil
    }.freeze

    def initialize(tree:, workflows:, documentation:)
      @tree = tree || {}
      @workflows = workflows || {}
      @documentation = documentation || {}
    end

    def call
      configs = Array(@tree["test_config_paths"])
      test_files = Array(@tree["test_files"])
      framework = detect_framework(test_files, configs)
      ci_commands = Array(@workflows["test_commands"])
      command = ci_commands.first || FRAMEWORK_DEFAULT_COMMANDS[framework]
      readme = @documentation.fetch("readme", {})

      {
        "test_files_detected" => @tree["test_file_count"].to_i.positive?,
        "test_file_count" => @tree["test_file_count"].to_i,
        "test_files" => test_files.first(20),
        "framework" => framework,
        "configuration_files" => configs,
        "ci_test_commands" => ci_commands,
        "detected_test_command" => command,
        "test_instructions_in_readme" => readme["has_testing_instructions"] == true,
        "notes" => notes(framework, test_files, ci_commands)
      }
    end

    private

      def detect_framework(test_files, configs)
        joined_configs = configs.join(" ")
        return "RSpec" if joined_configs.include?(".rspec") || joined_configs.include?("spec_helper")
        return "RSpec" if test_files.any? { |path| path.end_with?("_spec.rb") }
        return "Minitest" if test_files.any? { |path| path.end_with?("_test.rb") } || joined_configs.include?("test_helper")
        return "Jest" if joined_configs.match?(/jest\.config/)
        return "Vitest" if joined_configs.match?(/vitest\.config/)
        return "pytest" if joined_configs.include?("pytest") || joined_configs.include?("conftest.py")
        return "pytest" if test_files.any? { |path| path.end_with?("_test.py") }
        return "Go testing" if Array(@tree["manifests"]).include?("go.mod")
        return "Cargo test" if Array(@tree["manifests"]).include?("Cargo.toml")
        return "ExUnit" if Array(@tree["manifests"]).include?("mix.exs")
        return "PHPUnit" if Array(@tree["manifests"]).include?("composer.json")
        return ".NET test" if Array(@tree["manifests"]).any? { |path| path.end_with?(".csproj", ".sln") }
        return "JavaScript test runner" if test_files.any? { |path| path.match?(/\.(?:test|spec)\.[cm]?[jt]sx?\z/) }

        "Unknown"
      end

      def notes(framework, test_files, ci_commands)
        items = []
        if test_files.empty?
          items << "No test files were detected in the repository tree."
        else
          items << "#{test_files.size} test file path(s) were detected; this is evidence of tests, not proof that they pass."
        end
        items << "No test command was found in the GitHub Actions workflows." if ci_commands.empty?
        items << "Test framework inferred as #{framework} from repository files." unless framework == "Unknown"
        items
      end
  end
end
