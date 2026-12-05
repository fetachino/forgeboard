module WorkspaceScoping
  extend ActiveSupport::Concern

  included do
    before_action :set_workspace
  end

  private

    def set_workspace
      @workspace = Current.user.workspaces.find_by!(slug: params[:workspace_id])
      session[:workspace_id] = @workspace.id
    end

    def require_workspace_manager!
      return if @workspace.owner?(Current.user) || @workspace.memberships.exists?(user: Current.user, role: "admin")

      redirect_to workspace_path(@workspace), alert: "Only workspace owners and admins can change these settings."
    end
end
