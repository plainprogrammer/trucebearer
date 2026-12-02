class ClosingsController < ApplicationController
  before_action :require_host

  def show; end

  def create
    @game.close_joining! # does nothing when it is already closed
    redirect_to game_host_path(@game.public_id)
  end
end
