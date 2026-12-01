# The host's "Dismiss" on a flag banner (spec 049 D5, D9). Host only; the flag is addressed by its id, never by its power.
class BoardFlagDismissalsController < ApplicationController
  before_action :require_host
  before_action :no_store

  def create
    return stranger!(@game) unless params[:id].to_s.match?(/\A[1-9]\d*\z/)

    phase = find_phase(@game)
    return stranger!(@game) unless phase && phase.number <= @game.current_phase.number
    return game_over! if @game.over?

    flag = @game.dismiss_board_flag!(phase.number, params[:id].to_i)
    back(flag ? "Dismissed #{helpers.power_name(flag.power)}'s flag. The board is unchanged." : "That flag was already cleared.")
  rescue Phase::Gone
    back("That phase was taken back.")
  rescue Phase::Revealed
    back("That phase was already revealed.")
  rescue Game::Over
    game_over!
  end

  private

  def back(text)
    flash[:banner] = { "kind" => "info", "text" => text }
    redirect_to game_host_path(@game.public_id), status: :see_other
  end
end
