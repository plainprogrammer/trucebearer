class HostsController < ApplicationController
  before_action :require_host
  before_action :no_store # the page can carry the orders of a revealed phase

  def show
    @seats = @game.seats.index_by(&:power)
    @phase = @game.current_phase
    @over = !@phase.open? # an over game offers no reveal, edit, step-in, reissue or status; read from the phase the stream is named for
    @flags = @over ? [] : BoardFlag.open_in(@phase) # the open flags, one banner each
    @reopenable = @game.reopenable_phase # the entry to take back the latest reveal, also in a game that is over
    @declarable = @game.declarable_phase # the entry to end the game by a draw the table agreed: only an open game with a revealed phase
    latest = @game.history.last
    @results = latest && PhaseResults.new(latest)
  end
end
