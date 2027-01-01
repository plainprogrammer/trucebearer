# The host's confirmation page for retiring the game, and the retirement itself (docs/behavior/phase-lifecycle.md, "Retiring a game").
class RetirementsController < ApplicationController
  before_action :require_host
  before_action :game_over!, if: -> { @game.retired? } # already retired: the host page, and nothing written
  before_action :no_store

  def show
    @phase = @game.current_phase
  end

  def create
    @game.retire!(by: Current.account.id)
    redirect_to game_host_path(@game.public_id), status: :see_other
  end
end
