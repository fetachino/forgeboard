class HomeController < ApplicationController
  allow_unauthenticated_access only: %i[index methodology]

  def index
    if authenticated? && current_workspace
      redirect_to workspace_path(current_workspace)
      return
    end

    @categories = Health::Methodology::CATEGORIES
  end

  def methodology
    @categories = Health::Methodology::CATEGORIES
    @statuses = Health::Methodology::STATUSES
    @confidence = Health::Methodology::CONFIDENCE
  end
end
