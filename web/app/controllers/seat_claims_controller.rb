# A guest claims the seat their cookie holds with their account. The answers come in a fixed order (docs/behavior/access.md, "Seat claims"), so a stranger gets
# the one stranger response whatever else is true. The seat is read from the cookie alone: never through a step-in or the account.
class SeatClaimsController < ApplicationController
  def create
    game = find_game
    seat = game && cookie_seat_of(game)
    return stranger!(game) unless seat
    return if send_to_step_in(game, seat) # a host browser's foreign seat is a step-in to confirm, never a claim

    return sign_in_then_back(game) unless signed_in?

    case seat.claim_by(Current.account)
    when :claimed, :already then flash[:banner] = { "kind" => "info", "text" => "Your account now holds this seat." }
    when :taken then flash[:banner] = { "kind" => "warning", "text" => "That seat couldn't be claimed. Reload the page and try again." }
    end # :holds_other: the callout on the seat page says it in its own sentence
    redirect_to game_path(game.public_id), status: :see_other
  end
  private

  # The game's own page is stored through the narrow sign-in return path, so after any of the three sign-in routes the guest
  # arrives on the seat page, signed in, with the claim button. Nothing is written to the seat.
  def sign_in_then_back(game)
    store_return(game_path(game.public_id))
    redirect_to sign_in_path, status: :see_other
  end
end
