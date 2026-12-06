class AnalyzeRepositoryJob < ApplicationJob
  queue_as :analysis
  limits_concurrency to: 1, key: ->(repository_id) { "repository-analysis-#{repository_id}" }, duration: 10.minutes

  def perform(repository_id)
    repository = Repository.find(repository_id)
    if repository.analysis_running? && repository.updated_at > 10.minutes.ago
      Rails.logger.info("[forgeboard] analysis already running for repository=#{repository.id}")
      return
    end

    snapshot = repository.latest_snapshot
    if snapshot.nil?
      repository.update_columns(
        analysis_status: "failed",
        analysis_error: "No repository snapshot is available. Sync the repository first.",
        updated_at: Time.current
      )
      return
    end

    repository.update!(analysis_status: "running", analysis_error: nil)
    assessment = Health::Assessor.new(repository: repository, snapshot: snapshot).call

    record = HealthAssessment.find_or_initialize_by(snapshot_id: snapshot.id)
    record.assign_attributes(
      repository: repository,
      overall_score: assessment.overall_score,
      grade: assessment.grade,
      status: assessment.status,
      confidence: assessment.confidence,
      coverage: assessment.coverage,
      categories: assessment.categories,
      methodology_version: assessment.methodology_version,
      verified: assessment.verified,
      computed_at: assessment.computed_at
    )
    record.save!

    repository.update!(
      analysis_status: "completed",
      analysis_error: nil,
      last_analyzed_at: Time.current
    )
    WorkspaceUpdates.broadcast_event(
      repository.workspace,
      title: "Health assessment updated",
      detail: "#{repository.full_name}: #{record.overall_score}/100 (#{record.grade}), #{record.confidence.humanize.downcase} confidence.",
      provenance: "forgeboard"
    )
  rescue ActiveRecord::RecordNotFound
    Rails.logger.info("[forgeboard] repository #{repository_id} no longer exists; skipping analysis")
  rescue => error
    repository&.update_columns(
      analysis_status: "failed",
      analysis_error: error.message.truncate(1_000),
      updated_at: Time.current
    )
    raise
  end
end
