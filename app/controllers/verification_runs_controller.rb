class VerificationRunsController < ApplicationController
  include WorkspaceScoping
  before_action :set_repository
  before_action :set_run, only: %i[show status]
  rate_limit to: 10, within: 5.minutes, only: :create, with: -> { redirect_to workspace_repository_verification_runs_path(@workspace, @repository), alert: "Too many verification requests. Try again shortly." }

  def index
    @runs = @repository.verification_runs.recent.limit(20)
    @run = @repository.verification_runs.new(mode: "inspection")
    @sandbox_available = Reproducibility::Sandbox.new.availability_for(@repository)
  end

  def create
    @run = @repository.verification_runs.new(run_params.merge(initiated_by: Current.user, status: "queued"))
    if @run.save
      ReproducibilityVerificationJob.perform_later(@run.id)
      redirect_to workspace_repository_verification_run_path(@workspace, @repository, @run), notice: "Verification queued. Inspection runs immediately; isolated execution is opt-in."
    else
      @runs = @repository.verification_runs.recent.limit(20)
      @sandbox_available = Reproducibility::Sandbox.new.availability_for(@repository)
      render :index, status: :unprocessable_entity
    end
  end

  def show
    @steps = @run.steps.ordered
  end

  def status
    render json: {
      id: @run.id,
      status: @run.status,
      outcome: @run.outcome,
      summary: @run.summary,
      finished_at: @run.finished_at&.iso8601,
      in_progress: !@run.terminal?
    }
  end

  private

    def set_repository
      @repository = @workspace.repositories.find(params[:repository_id])
    end

    def set_run
      @run = @repository.verification_runs.find(params[:id])
    end

    def run_params
      params.require(:verification_run).permit(:mode, :build_command, :test_command)
    end
end
