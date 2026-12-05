module Documentation
  # Extracts structured documentation evidence from the README and the file
  # tree. It never guesses: absent files and missing sections are reported as
  # gaps rather than filled with generic praise.
  class Analyzer
    SECTION_PATTERNS = {
      "installation" => /install|set ?up|getting started|quick ?start|prerequisites|requirements/i,
      "usage" => /usage|how to use|examples?|walkthrough/i,
      "testing" => /test|spec|verification/i,
      "contributing" => /contribut/i,
      "architecture" => /architect|design|structure|internals|how it works/i,
      "security" => /security|vulnerabilit/i
    }.freeze
    INSTALL_COMMANDS = /(?:bundle install|npm (?:ci|install)|yarn install|pnpm install|pip install|poetry install|cargo build|go mod download|docker compose up|docker build|make install)/i
    TEST_COMMANDS = /\b(?:bundle exec rspec|bin\/rails test|npm test|yarn test|pnpm test|pytest|go test|cargo test|mix test|dotnet test)\b/i
    MAX_README_BYTES = 120_000

    def initialize(readme:, tree:)
      @readme = readme || {}
      @tree = tree || {}
    end

    def call
      content = @readme["content"].to_s
      truncated = content.bytesize > MAX_README_BYTES
      content = content.byteslice(0, MAX_README_BYTES).to_s if truncated
      headings = extract_headings(content)
      sections = SECTION_PATTERNS.transform_values do |pattern|
        headings.any? { |heading| heading.match?(pattern) }
      end
      code_blocks = content.scan(/^\s*```/).size / 2
      has_install = sections["installation"] || content.match?(INSTALL_COMMANDS)
      has_testing = sections["testing"] || content.match?(TEST_COMMANDS)
      community = @tree.fetch("community", {})
      docs_paths = Array(@tree["docs_paths"])

      readme = {
        "present" => content.present?,
        "path" => @readme["path"],
        "character_count" => content.length,
        "truncated" => truncated,
        "heading_count" => headings.size,
        "headings" => headings.first(30),
        "sections" => sections,
        "has_installation_instructions" => !!has_install,
        "has_testing_instructions" => !!has_testing,
        "has_usage_examples" => sections["usage"] || code_blocks.positive?,
        "code_block_count" => code_blocks
      }

      files = {
        "readme" => @readme["path"],
        "license" => community["license"],
        "contributing" => community["contributing"],
        "code_of_conduct" => community["code_of_conduct"],
        "security" => community["security"],
        "changelog" => community["changelog"],
        "authors" => community["authors"],
        "architecture" => community["architecture"]
      }

      docs = {
        "present" => docs_paths.any?,
        "file_count" => @tree["docs_file_count"].to_i,
        "paths" => docs_paths.first(20)
      }

      {
        "readme" => readme,
        "files" => files,
        "docs_directory" => docs,
        "strengths" => strengths(readme, files, docs),
        "gaps" => gaps(readme, files, docs)
      }
    end

    private

      def extract_headings(content)
        content.each_line.filter_map do |line|
          line[/\A\#{1,6}\s+(.+?)\s*\#*\s*\z/, 1]&.strip.presence
        end.first(150)
      end

      def strengths(readme, files, docs)
        items = []
        items << "README is present at #{readme["path"] || "the repository root"}" if readme["present"]
        items << "README documents installation or setup" if readme["has_installation_instructions"]
        items << "README includes usage examples" if readme["has_usage_examples"]
        items << "README documents how to run tests" if readme["has_testing_instructions"]
        items << "License file found at #{files["license"]}" if files["license"]
        items << "Contributing guide found" if files["contributing"]
        items << "Code of conduct found" if files["code_of_conduct"]
        items << "Security policy found" if files["security"]
        items << "Changelog found" if files["changelog"]
        items << "#{docs["file_count"]} documentation file(s) under docs/" if docs["present"]
        items
      end

      def gaps(readme, files, docs)
        items = []
        items << "No README found" unless readme["present"]
        items << "README does not explain installation" if readme["present"] && !readme["has_installation_instructions"]
        items << "No license file found" unless files["license"]
        items << "No contributing guide" unless files["contributing"]
        items << "No security policy" unless files["security"]
        items << "No changelog" unless files["changelog"]
        items << "No docs/ directory" unless docs["present"]
        items
      end
  end
end
