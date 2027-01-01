# The host's confirmation page for taking back the latest reveal, and the reopening itself. Every URL carries the number of
# the phase to reopen, as the reveal's does, so a stale tap can never reopen a different phase than the one on the host's screen.
class ReopeningsController < ApplicationController
  SENTENCES = {
    not_revealed: "That phase isn't revealed, so there is nothing to reopen.",
    not_latest: "Only the latest revealed phase can be reopened."
  }.freeze

  before_action :require_host
  before_action :find_target
  before_action :no_store # the warning holds a total of saved orders, set after the access checks like every page that holds one

  def show
    @preview = @game.reopen_preview # nil in a game that is over: no phase follows to remove
  end

  def create
    reopened = @game.reopen_latest!(@phase.number, by: Current.account.id)
    removed = reopened.reopenings.last.discarded["phase"]
    flash[:banner] = { "kind" => "info", "text" => "#{reopened.title} is open again.#{" #{removed['title']} was removed." if removed}" }
    redirect_to game_host_path(@game.public_id), status: :see_other
  rescue Game::NotReopenable => error # a race lost to a reveal or to another reopening: the same banners
    refuse(error.reason)
  end

  private

  # A later, unknown or malformed number is the stranger response. Every other refusal is a banner on the host page (303), checked in the order
  # the model raises them: not revealed, then the chain, then not the latest, so a request that matches the last two shows the chain.
  def find_target
    return game_over! if @game.retired? # no banner, the host page says it; before the number, which may be one a reopening removed

    @phase = find_phase(@game)
    return stranger!(@game) unless @phase && @phase.number <= @game.current_phase.number

    reason = if @phase.open? then :not_revealed
    elsif @game.open_phase&.reopened? then :chain
    elsif @phase != @game.history.last then :not_latest
    end
    refuse(reason) if reason
  end

  def refuse(reason)
    open = @game.open_phase # nil when a reveal that ended the game landed since the check: then it is no chain, only not the latest
    text = reason == :chain && open ? "Reveal #{open.title} again before reopening an earlier phase." : SENTENCES.fetch(reason == :chain ? :not_latest : reason)
    flash[:banner] = { "kind" => "info", "text" => text }
    redirect_to game_host_path(@game.public_id), status: :see_other
  end
end
