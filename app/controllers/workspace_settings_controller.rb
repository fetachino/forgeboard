class WorkspaceSettingsController < ApplicationController
  include WorkspaceScoping
  before_action :require_workspace_manager!, only: %i[update regenerate_webhook_secret]

  def show
    load_settings
  end

  def update
    if @workspace.update(params.require(:workspace).permit(:name))
      redirect_to workspace_settings_path(@workspace), notice: "Workspace updated."
    else
      load_settings
      render :show, status: :unprocessable_entity
    end
  end

  def regenerate_webhook_secret
    if @workspace.repositories.none?
      redirect_to workspace_settings_path(@workspace), alert: "Connect a repository before configuring a webhook secret."
      return
    end

    secret = SecureRandom.hex(32)
    @workspace.repositories.find_each { |repository| repository.update!(webhook_secret: secret) }
    flash[:webhook_secret] = secret
    redirect_to workspace_settings_path(@workspace), notice: "A new webhook secret was generated for this workspace's repositories. Copy it now; it will not be shown again."
  end

  private

    def load_settings
      @repositories = @workspace.repositories.order(:full_name)
      @webhook_events = WebhookEvent.where(repository_id: @repositories.map(&:id)).recent.limit(12)
      @webhook_endpoint = github_webhook_url(host: request.host_with_port, protocol: request.protocol)
      @global_webhook_secret = ENV["GITHUB_WEBHOOK_SECRET"].present?
      @per_repository_secrets = @repositories.any? { |repository| repository.webhook_secret.present? }
      @queue_pending = @queue_failed = @queue_recurring = nil
      if defined?(SolidQueue::Job)
        connection = SolidQueue::Job.connection
        @queue_pending = SolidQueue::Job.where(finished_at: nil).count if connection.table_exists?("solid_queue_jobs")
        @queue_failed = SolidQueue::FailedExecution.count if connection.table_exists?("solid_queue_failed_executions")
        @queue_recurring = SolidQueue::RecurringTask.count if connection.table_exists?("solid_queue_recurring_tasks")
      end
    end
end
