# Temporary body (spec 043 phase 3): the host link no longer grants a right. The account that hosts the game is sent to its page and
# everyone else gets the stranger response. A later phase makes this the claim page (spec 043 D4).
class HostLinksController < ApplicationController
  # Declared before the rate limit, so a 429 carries it too, and every outcome looks alike (spec D4).
  before_action { response.set_header("Referrer-Policy", "no-referrer") }
  rate_limit to: 20, within: 1.minute, scope: :links, by: -> { client_key }, with: -> { too_many_tries }

  def show
    game = find_game
    return redirect_to(own_seat_target(game), status: :see_other) if game && host?(game)

    stranger!(game)
  end
end
