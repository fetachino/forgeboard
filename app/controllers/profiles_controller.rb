class ProfilesController < ApplicationController
  def show
    @user = Current.user
    @workspaces = @user.workspaces.order(:created_at)
    @recent_runs = @user.verification_runs.recent.limit(5)
  end

  def update
    @user = Current.user
    attributes = params.require(:user).permit(:name, :email_address)

    if params.dig(:user, :password).present?
      unless @user.authenticate(params.dig(:user, :current_password).to_s)
        redirect_to profile_path, alert: "Your current password is incorrect."
        return
      end

      attributes[:password] = params.dig(:user, :password)
      attributes[:password_confirmation] = params.dig(:user, :password_confirmation)
    end

    if @user.update(attributes)
      redirect_to profile_path, notice: "Profile updated."
    else
      @workspaces = @user.workspaces.order(:created_at)
      @recent_runs = @user.verification_runs.recent.limit(5)
      render :show, status: :unprocessable_entity
    end
  end
end
