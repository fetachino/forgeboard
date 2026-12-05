class ErrorsController < ApplicationController
  allow_unauthenticated_access
  layout "application"

  def not_found
    render :not_found, status: :not_found
  end

  def unprocessable_entity
    render :unprocessable_entity, status: :unprocessable_entity
  end

  def internal_server_error
    render :internal_server_error, status: :internal_server_error
  end
end
