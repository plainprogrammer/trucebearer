# The host's confirmation page for ending the game by a draw the table agreed, and the draw itself. The number is the latest revealed
# phase, as a reveal's and a reopening's is, so a stale tap can never end the game after a different phase than the one on the host's screen.
class DrawsController < ApplicationController
  SENTENCES = {
    over: "The game is already over.",
    none_revealed: "Reveal a phase before declaring a draw.",
    not_latest: "The game has moved on. Check the host page and try again."
  }.freeze

  before_action :require_host
  before_action :find_target
  before_action :no_store # the warning holds a total of saved orders, set after the access checks like every page that holds one

  def show
    @preview = @game.reopen_preview
  end

  def create
    @game.declare_draw!(@phase.number, by: Current.account.id)
    flash[:banner] = { "kind" => "info", "text" => "The game ended in a draw." }
    redirect_to game_host_path(@game.public_id), status: :see_other
  rescue Game::DrawRefused => error # a race lost to a reveal, a reopening or another draw: the same banners
    refuse(error.reason)
  end

  private

  # A number that is not plain, or names no phase or one after the current phase, is the stranger response; every other refusal is a banner
  # on the host page (303), in the order the model checks them.
  def find_target
    return game_over! if @game.retired? # no banner, the host page says it; before the number, which may be one a reopening removed

    @phase = find_phase(@game)
    return stranger!(@game) unless @phase && @phase.number <= @game.current_phase.number

    reason = @game.draw_refusal(@phase.number)
    refuse(reason) if reason
  end

  def refuse(reason)
    return game_over! if Game.retired_now?(@game.id) # retired while the request was being checked: no banner, as above

    open = @game.open_phase # nil when a reveal or a draw that ended the game landed since the check: then it is no chain, only over
    text = reason == :chain && open ? "Reveal #{open.title} again before declaring a draw." : SENTENCES.fetch(reason == :chain ? :over : reason)
    flash[:banner] = { "kind" => "info", "text" => text }
    redirect_to game_host_path(@game.public_id), status: :see_other
  end
end
