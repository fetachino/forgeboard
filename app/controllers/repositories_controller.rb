class RepositoriesController < ApplicationController
  include WorkspaceScoping

  def index
    @repositories = @workspace.repositories.includes(:snapshots, :health_assessments).order(:full_name)
    @assessments = latest_assessments(@repositories)
  end

  def new
    @repository = @workspace.repositories.new
  end

  def create
    @repository = Repositories::Connector.new(
      workspace: @workspace,
      full_name: params.dig(:repository, :full_name),
      user: Current.user
    ).call
    redirect_to workspace_repository_path(@workspace, @repository), notice: "#{@repository.full_name} was added. The first sync is running."
  rescue Repositories::Connector::InvalidRepository => error
    @repository = @workspace.repositories.new(full_name: params.dig(:repository, :full_name))
    @connection_error = error.message
    render :new, status: :unprocessable_entity
  end

  def show
    @repository = @workspace.repositories.find(params[:id])
    @snapshot = @repository.latest_snapshot
    @assessment = @repository.latest_assessment
    @commits = @repository.commits.order(committed_at: :desc).limit(6)
    @releases = @repository.releases.published.recent.limit(4)
    @workflow_runs = @repository.workflow_runs.completed.recent.limit(6)
    @verification_runs = @repository.verification_runs.recent.limit(3)
    @latest_verification = @repository.latest_verification_run
    @open_pull_requests = @repository.pull_requests.where(state: "open").order(github_updated_at: :desc).limit(5)
    @syncing = @repository.sync_in_progress? || @repository.analysis_in_progress?
  end

  def destroy
    repository = @workspace.repositories.find(params[:id])
    repository.destroy!
    redirect_to workspace_repositories_path(@workspace), notice: "#{repository.full_name} was removed from this workspace."
  end

  def refresh
    repository = @workspace.repositories.find(params[:id])
    if repository.sync_in_progress?
      redirect_to workspace_repository_path(@workspace, repository), notice: "A sync is already in progress."
    else
      repository.update_columns(sync_status: "queued", sync_error: nil, updated_at: Time.current)
      SyncRepositoryJob.perform_later(repository.id, trigger: "manual")
      redirect_to workspace_repository_path(@workspace, repository), notice: "Sync queued. The overview will update when GitHub data arrives."
    end
  end

  def status
    repository = @workspace.repositories.find(params[:id])
    assessment = repository.latest_assessment
    render json: {
      id: repository.id,
      sync_status: repository.sync_status,
      analysis_status: repository.analysis_status,
      sync_error: repository.sync_error,
      analysis_error: repository.analysis_error,
      synced_at: repository.synced_at&.iso8601,
      overall_score: assessment&.overall_score,
      grade: assessment&.grade,
      status: assessment&.status,
      in_progress: repository.sync_in_progress? || repository.analysis_in_progress?
    }
  end

  private

    def latest_assessments(repositories)
      HealthAssessment.where(repository_id: repositories.map(&:id))
        .order(computed_at: :desc)
        .group_by(&:repository_id)
        .transform_values(&:first)
    end
end
