class HealthAssessmentsController < ApplicationController
  include WorkspaceScoping

  def show
    @repository = @workspace.repositories.find(params[:repository_id])
    @assessment = @repository.latest_assessment
    @snapshot = @assessment&.snapshot || @repository.latest_snapshot
    @history = @repository.health_assessments.recent.limit(8)
    @latest_execution = @repository.verification_runs.completed.order(finished_at: :desc).detect(&:executed?)
  end
end
