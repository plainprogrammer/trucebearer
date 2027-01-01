class ClosingsController < ApplicationController
  before_action :require_host
  before_action :game_over!, if: -> { @game.retired? } # joining closed with the retirement

  def show; end

  def create
    @game.close_joining!(by: Current.account.id) # does nothing when it is already closed
    redirect_to game_host_path(@game.public_id)
  end
end
