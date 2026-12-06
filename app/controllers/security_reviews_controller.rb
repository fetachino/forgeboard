class SecurityReviewsController < ApplicationController
  include WorkspaceScoping

  def show
    @repository = @workspace.repositories.find(params[:repository_id])
    @snapshot = @repository.latest_snapshot
    @review = @snapshot&.payload&.fetch("security_review", {}) || {}
    @assessment = @repository.latest_assessment
  end
end
