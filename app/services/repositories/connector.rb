module Repositories
  # Validates and normalizes user input before a repository is added.
  class Connector
    class InvalidRepository < StandardError; end

    GITHUB_URL = %r{\Ahttps?://(?:www\.)?github\.com/}i
    SCP_URL = %r{\Agit@github\.com:}i

    def initialize(workspace:, full_name:, user: nil)
      @workspace = workspace
      @full_name = full_name
      @user = user
    end

    def call
      normalized = normalize(@full_name)
      validate!(normalized)

      if @workspace.repositories.exists?(full_name: normalized)
        raise InvalidRepository, "#{normalized} is already in this workspace."
      end

      repository = @workspace.repositories.create!(
        full_name: normalized,
        name: normalized.split("/").last,
        owner_login: normalized.split("/").first,
        added_by: @user,
        sync_status: "queued"
      )
      SyncRepositoryJob.perform_later(repository.id)
      repository
    end

    private

      def normalize(value)
        result = value.to_s.strip
        result = result.sub(GITHUB_URL, "")
        result = result.sub(SCP_URL, "")
        result = result.split(/[?#]/).first.to_s
        result = result.sub(/\.git\z/i, "")
        result.sub(%r{/\z}, "").downcase
      end

      def validate!(full_name)
        parts = full_name.split("/")
        unless parts.length == 2 &&
               parts.all? { |part| part.match?(/\A[a-zA-Z0-9_.-]{1,100}\z/) } &&
               !full_name.include?("..")
          raise InvalidRepository, "Enter a GitHub repository as owner/name or a full GitHub URL."
        end
      end
  end
end
