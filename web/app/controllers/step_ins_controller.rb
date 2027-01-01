# The host's confirmation page for stepping into a seat, the record, and leaving.
class StepInsController < ApplicationController
  before_action :require_host
  before_action :find_power_and_seat, only: %i[show create]
  before_action :find_phase_or_redirect, only: %i[show create]

  def show; end

  def create
    entry = @game.step_in!(@phase, @power, unheld: params[:unheld] == "1", by: Current.account.id) # written before the redirect, so before any page shows an order
    case entry.status
    when :recorded
      remember_step_in(@game, entry.row)
      redirect_to game_step_in_orders_path(@game.public_id, @power, @phase.number), status: :see_other
    when :revealed # the phase was revealed between the page's check and the write: nothing was written
      phase_revealed!
    when :gone # a reopening removed the phase since the confirmation was drawn: nothing was written
      flash[:banner] = { "kind" => "info", "text" => "That phase was taken back." }
      redirect_to game_step_in_path(@game.public_id, @power, @game.current_phase.number), status: :see_other
    when :taken # the seat got a holder, by a join or a reissue, after the host read the unheld words
      flash[:banner] = { "kind" => "info", "text" => "Someone took that seat. Confirm again." }
      redirect_to game_step_in_path(@game.public_id, @power, @phase.number), status: :see_other
    else # :unheld_form: a form without the marker never writes under the wrong words
      redirect_to game_step_in_path(@game.public_id, @power, @phase.number), status: :see_other
    end
  end

  # Leaving ends this browser's step-in. It always redirects, so a repeat is harmless.
  def destroy
    cookies.delete(step_in_cookie_name(@game.public_id))
    redirect_to own_seat_target(@game), status: :see_other
  end

  private

  # A power the game's map has that is not the host's own. Its seat may not exist yet (a power nobody holds, docs/behavior/orders.md, "Stepping into a power nobody holds"); anything else
  # is the stranger response.
  def find_power_and_seat
    @power = params[:power].to_s
    return stranger!(@game) unless RulesEngine.powers.any? { |power| power.id.to_s == @power }

    @seat = @game.seats.find_by(power: @power)
    stranger!(@game) if @seat && @seat == @game.host_seat
  end

  # A later, unknown or malformed number is a stranger; a revealed one goes to the open phase's confirmation.
  def find_phase_or_redirect
    return game_over! if @game.retired? # before the number, which may be one a reopening removed

    @phase = find_phase(@game)
    current = @game.current_phase
    return stranger!(@game) unless @phase && @phase.number <= current.number
    return game_over! if @game.over?

    phase_revealed! unless @phase.open?
  end

  # The one answer to a phase that has been revealed: the open phase's confirmation, or the over-game answer when no phase is open.
  def phase_revealed!
    current = @game.current_phase
    return game_over! if @game.over?

    flash[:banner] = { "kind" => "info", "text" => "That phase was already revealed. Check the new phase and confirm again." }
    redirect_to game_step_in_path(@game.public_id, @power, current.number), status: :see_other
  end
end
