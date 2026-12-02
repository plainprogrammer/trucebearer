# The host's reveal of a phase (spec 022 FR-7). Every URL carries the phase number, so a repeated or stale request can
# never reveal a different phase than the one the host was looking at (D7).
class RevealsController < ApplicationController
  before_action :require_host
  before_action :find_open_or_redirect
  before_action :no_store # the page can hold a flag's note (spec 171 D5); after the two checks above, so the stranger response and the redirects are untouched

  def show
    @pending = @phase.pending
    @nothing_to_order = @phase.seat_statuses.all?(&:idle) # no power is waited for, and the table still sees the results (spec 046 AC-4.6)
    @flags = BoardFlag.open_in(@phase) # the open flags, as the host page reads them (spec 049 D4; the warning is spec 171)
  end

  def create
    result = begin
      @phase.reveal!
    rescue Phase::Gone # a reopening took this phase back between the page and the tap (spec 047 D10)
      flash[:banner] = { "kind" => "info", "text" => "That phase was taken back." }
      return redirect_to(game_host_path(@game.public_id), status: :see_other)
    rescue RulesEngine::InvalidInput => error
      # The message can hold an order, so it is neither shown nor logged (spec 022 AC-4.10).
      Rails.logger.warn("reveal failed: #{error.class}")
      return render(:failed, status: :unprocessable_content)
    end
    text = if result.status == :revealed
      revealed_text
    else
      "That phase was already revealed."
    end
    flash[:banner] = { "kind" => "info", "text" => text }
    redirect_to game_host_path(@game.public_id), status: :see_other
  end

  private

  # The banner after a reveal: the phase it opened, or that the game is over and who won (spec 046 AC-5.4, D11).
  def revealed_text
    open = @game.open_phase
    return "#{@phase.title} was revealed. It is now #{open.title}." if open

    victory = @game.victory
    "#{@phase.title} was revealed. The game is over#{victory ? ": #{helpers.power_name(victory.power)} won" : ""}."
  end

  # A later or unknown number is the stranger response. A revealed phase is not an error for the host (AC-4.11).
  def find_open_or_redirect
    @phase = find_phase(@game)
    return stranger!(@game) unless @phase && @phase.number <= @game.current_phase.number
    return game_over! if @game.over?
    return if @phase.open?

    flash[:banner] = { "kind" => "info", "text" => "That phase was already revealed." }
    redirect_to game_host_path(@game.public_id), status: :see_other
  end
end
