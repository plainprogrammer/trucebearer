# One revealed phase's results for the host, the reading view (spec 025 D4, D5, D8). The banners for dislodged units are drawn only
# for the latest revealed phase, because "it retreats or disbands in the next phase" is no longer true of an earlier one.
class HostResultsController < ApplicationController
  before_action :require_host
  before_action :find_revealed_or_stranger
  before_action :no_store

  def show
    @results = PhaseResults.new(@phase)
    @latest = @phase == @game.history.last
  end

  private

  # A phase the host has reopened is open again: its results are gone and the host goes to the host page (spec 047 D7).
  def find_revealed_or_stranger
    @phase = find_phase(@game)
    return redirect_to(game_host_path(@game.public_id), status: :see_other) if @phase&.reopened?

    stranger!(@game) unless @phase && !@phase.open?
  end
end
