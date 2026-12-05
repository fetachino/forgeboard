class ApplicationController < ActionController::Base
  include Authentication
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  helper_method :current_user, :current_workspace

  private

    def current_user
      Current.user
    end

    def current_workspace
      @current_workspace ||= if instance_variable_defined?(:@workspace) && @workspace.present?
        @workspace
      elsif session[:workspace_id].present?
        Current.user&.workspaces&.find_by(id: session[:workspace_id])
      end
      @current_workspace ||= Current.user&.personal_workspace
    end
end
