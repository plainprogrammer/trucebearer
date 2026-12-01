class HostsController < ApplicationController
  before_action :require_host
  before_action :no_store # the page can carry the orders of a revealed phase (spec 025 D9), and the host link once (spec 021 D6)

  def show
    @host_token = flash[:host_token]
    @seats = @game.seats.index_by(&:power)
    @over = @game.over? # an over game offers no reveal, edit, step-in, reissue or status (spec 046 D11)
    @phase = @game.current_phase
    @flags = @over ? [] : BoardFlag.open_in(@phase) # the open flags, one banner each (spec 049 D4)
    @reopenable = @game.reopenable_phase # the entry to take back the latest reveal, also in a game that is over (spec 047 D3, D9)
    @declarable = @game.declarable_phase # the entry to end the game by a draw the table agreed: only an open game with a revealed phase (spec 050 D5)
    latest = @game.history.last
    @results = latest && PhaseResults.new(latest)
  end
end
