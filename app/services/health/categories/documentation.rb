module Health
  module Categories
    class Documentation < Health::Category
      KEY = "documentation"

      def call
        documentation = payload.fetch("documentation", {})
        readme = documentation.fetch("readme", {})
        files = documentation.fetch("files", {})
        docs = documentation.fetch("docs_directory", {})

        if documentation.empty? || (!snapshot.available?("tree") && readme["present"] != true)
          return unavailable_result(
            summary: "No documentation evidence was captured from the repository tree or README.",
            detail: "The repository tree was unavailable and no README content was returned.",
            signals: {}
          )
        end

        readme_present = readme["present"] == true
        characters = readme["character_count"].to_i
        score = 0
        score += 25 if readme_present
        score += 15 if characters >= 1_500
        score += 15 if readme["has_installation_instructions"]
        score += 10 if readme["has_usage_examples"]
        score += 5 if readme["has_testing_instructions"]
        score += 10 if files["license"]
        score += 5 if files["contributing"]
        score += 5 if files["security"]
        score += 3 if files["code_of_conduct"]
        score += 4 if docs["present"]
        score += 3 if files["changelog"]

        evidence = [
          evidence(
            label: "README",
            detail: readme_present ? "#{readme["path"]} is #{characters} characters with #{readme["heading_count"].to_i} heading(s)#{readme["truncated"] ? " (truncated for storage)" : ""}." : "No README was found.",
            status: readme_present ? "supports" : "concerns"
          ),
          evidence(
            label: "Installation guidance",
            detail: readme["has_installation_instructions"] ? "README includes installation or setup guidance." : "README does not include installation or setup guidance.",
            source: "forgeboard",
            status: readme["has_installation_instructions"] ? "supports" : "concerns"
          ),
          evidence(
            label: "Usage examples",
            detail: readme["has_usage_examples"] ? "README includes usage examples or code blocks." : "README has no usage section or code blocks.",
            source: "forgeboard",
            status: readme["has_usage_examples"] ? "supports" : "concerns"
          ),
          evidence(
            label: "Testing guidance",
            detail: readme["has_testing_instructions"] ? "README explains how to run tests." : "README does not explain how to run tests.",
            source: "forgeboard",
            status: readme["has_testing_instructions"] ? "supports" : "info"
          ),
          evidence(
            label: "License",
            detail: files["license"] ? "#{files["license"]} found." : "No license file was found at the repository root.",
            status: files["license"] ? "supports" : "concerns"
          ),
          evidence(
            label: "Contributing and security",
            detail: [ files["contributing"] ? "contributing guide" : nil, files["security"] ? "security policy" : nil, files["code_of_conduct"] ? "code of conduct" : nil ].compact.presence&.join(", ")&.then { |items| "Found: #{items}." } || "No contributing guide, security policy or code of conduct found.",
            status: [ files["contributing"], files["security"], files["code_of_conduct"] ].compact.any? ? "supports" : "info"
          ),
          evidence(
            label: "Additional documentation",
            detail: docs["present"] ? "#{docs["file_count"]} file(s) under docs/." : "No docs/ directory was found.",
            source: "forgeboard",
            status: docs["present"] ? "supports" : "info"
          )
        ]

        if files["changelog"]
          evidence << evidence(label: "Changelog", detail: "#{files["changelog"]} found.", status: "supports")
        end

        summary_parts = []
        summary_parts << (readme_present ? "README present (#{characters} characters)" : "No README")
        summary_parts << (files["license"] ? "license present" : "no license file")
        summary_parts << (files["contributing"] ? "contributing guide present" : "no contributing guide")
        summary = summary_parts.join("; ") + "."

        result(
          score: score,
          summary: summary,
          evidence: evidence,
          availability: snapshot.available?("tree") ? "available" : "partial",
          signals: {
            "readme_present" => readme_present,
            "readme_characters" => characters,
            "readme_headings" => readme["heading_count"].to_i,
            "installation_guidance" => readme["has_installation_instructions"] == true,
            "usage_examples" => readme["has_usage_examples"] == true,
            "license" => files["license"],
            "contributing" => files["contributing"],
            "security" => files["security"],
            "docs_directory" => docs["present"] == true,
            "docs_files" => docs["file_count"].to_i
          }
        )
      end
    end
  end
end
