class WorkspacesController < ApplicationController
  def show
    @workspace = Current.user.workspaces.find_by!(slug: params[:id])
    session[:workspace_id] = @workspace.id
    @repositories = @workspace.repositories
      .includes(:snapshots, :health_assessments)
      .order(:full_name)
    @assessments = latest_assessments(@repositories)
    @average_score = average_score(@assessments)
    @verified_count = @repositories.count { |repository| repository.latest_verified_run.present? }
    @attention_repositories = @repositories.select do |repository|
      assessment = @assessments[repository.id]
      assessment.nil? || assessment.overall_score < 70
    end
    @recent_events = recent_events(@repositories)
    @webhook_events = WebhookEvent.where(repository_id: @repositories.map(&:id)).recent.limit(5)
  end

  private

    def latest_assessments(repositories)
      HealthAssessment.where(repository_id: repositories.map(&:id))
        .order(computed_at: :desc)
        .group_by(&:repository_id)
        .transform_values(&:first)
    end

    def average_score(assessments)
      scores = assessments.values.map(&:overall_score)
      return nil if scores.empty?

      (scores.sum / scores.size.to_f).round
    end

    def recent_events(repositories)
      return [] if repositories.empty?

      ids = repositories.map(&:id)
      commits = RepositoryCommit.where(repository_id: ids).order(committed_at: :desc).limit(5)
      releases = Release.where(repository_id: ids).order(published_at: :desc).limit(3)
      runs = VerificationRun.where(repository_id: ids).completed.order(finished_at: :desc).limit(3)

      events = commits.map do |commit|
        { at: commit.committed_at, kind: "commit", title: "Commit on #{commit.repository.name}",
          detail: commit.summary_line, url: commit.html_url, provenance: "github" }
      end
      events += releases.map do |release|
        { at: release.published_at, kind: "release", title: "#{release.repository.name} released #{release.tag_name}",
          detail: release.name.presence || "Published release", url: release.html_url, provenance: "github" }
      end
      events += runs.map do |run|
        { at: run.finished_at, kind: "verification", title: "Verification on #{run.repository.name}",
          detail: run.outcome_label, url: workspace_repository_verification_run_path(run.repository.workspace, run.repository, run),
          provenance: "verification" }
      end
      events.compact.reject { |event| event[:at].nil? }.sort_by { |event| event[:at] }.reverse.first(8)
    end
end
