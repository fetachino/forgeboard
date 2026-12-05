class ComparisonsController < ApplicationController
  include WorkspaceScoping

  def show
    @repositories = @workspace.repositories.includes(:health_assessments).order(:full_name)
    selected_ids = Array(params[:ids]).reject(&:blank?).map(&:to_i)
    @selected = selected_ids.any? ? @repositories.select { |repository| selected_ids.include?(repository.id) } : @repositories
    @selected = @selected.first(4)
    @assessments = @selected.index_with(&:latest_assessment)
    @categories = Health::Methodology::CATEGORIES
    @scores = @selected.index_with { |repository| @assessments[repository]&.overall_score }
  end
end
