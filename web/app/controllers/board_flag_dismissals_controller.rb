# The host's "Dismiss" on a flag banner. Host only; the flag is addressed by its id, never by its power.
class BoardFlagDismissalsController < ApplicationController
  RETURN_TO_REVEAL = "reveal".freeze # the one value of return_to the server honors; a switch, never a destination

  before_action :require_host
  before_action :no_store

  def create
    return stranger!(@game) unless params[:id].to_s.match?(/\A[1-9]\d*\z/)

    return game_over! if @game.retired? # before the number, which may be one a reopening removed

    phase = find_phase(@game)
    return stranger!(@game) unless phase && phase.number <= @game.current_phase.number
    return game_over! if @game.over?

    flag = @game.dismiss_board_flag!(phase.number, params[:id].to_i, by: Current.account.id)
    back(flag ? "Dismissed #{helpers.power_name(flag.power)}'s flag. The board is unchanged." : "That flag was already cleared.", open_phase: phase)
  rescue Phase::Gone
    back("That phase was taken back.")
  rescue Phase::Revealed
    back("That phase was already revealed.")
  rescue Game::Over
    game_over!
  end

  private

  # The reveal screen when the dismissal came from it and the phase is still open; otherwise the host page, as before.
  def back(text, open_phase: nil)
    flash[:banner] = { "kind" => "info", "text" => text }
    from_reveal = open_phase && params[:return_to] == RETURN_TO_REVEAL
    target = from_reveal ? game_reveal_path(@game.public_id, open_phase.number) : game_host_path(@game.public_id)
    redirect_to target, status: :see_other
  end
end
