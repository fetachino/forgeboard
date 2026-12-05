module Dependencies
  # Dependency-management evidence. Security alert availability depends on the
  # token's permission, so an unavailable answer is kept separate from "off".
  class Evidence
    def initialize(tree:, security_alerts: nil)
      @tree = tree || {}
      @security_alerts = security_alerts
    end

    def call
      manifests = Array(@tree["manifests"])
      lockfiles = Array(@tree["lockfiles"])

      {
        "manifests" => manifests,
        "lockfiles" => lockfiles,
        "dependabot_config" => @tree["dependabot"],
        "renovate_config" => @tree["renovate"],
        "security_alerts" => {
          "available" => !@security_alerts.nil?,
          "enabled" => @security_alerts
        },
        "notes" => notes(manifests, lockfiles)
      }
    end

    private

      def notes(manifests, lockfiles)
        items = []
        items << "No dependency manifest found." if manifests.empty?
        items << "No lockfile found; resolved dependency versions are not pinned." if lockfiles.empty? && manifests.any?
        items << "Dependabot configuration found." if @tree["dependabot"]
        items << "Renovate configuration found." if @tree["renovate"]
        items
      end
  end
end
