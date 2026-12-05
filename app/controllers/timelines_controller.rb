class TimelinesController < ApplicationController
  include WorkspaceScoping

  def show
    @repository = @workspace.repositories.find(params[:repository_id])
    @events = Repositories::Timeline.new(@repository).call
  end
end
