# The claim page and the claim of a playtest game. The host link and the host cookie only prove a claim; the right
# to host is the account. The GET and the POST run the same ordered checks, so they cannot disagree.
class HostLinksController < ApplicationController
  # Declared before the rate limit, so a 429 carries it too, and every outcome looks alike.
  before_action { response.set_header("Referrer-Policy", "no-referrer") }
  before_action :no_store
  rate_limit to: 20, within: 1.minute, scope: :links, by: -> { client_key }, with: -> { too_many_tries }

  def show = answer(find_game)

  def create = answer(find_game, claim: true)

  private

  # The ordered checks (docs/behavior/access.md, "Playtest games and claiming"): the game's own host account, the proof, signed out, then signed in.
  def answer(game, claim: false)
    return redirect_to(own_seat_target(game), status: :see_other) if game && host?(game)

    token = claim_proof(game)
    return stranger!(game) unless token
    return sign_in_prompt(game, token) unless signed_in?

    claim ? claim!(game, token) : render_claim(game, token)
  end

  # Signed out with the right proof: remember the way back (the token only if the link carried it) and send the person to sign in.
  def sign_in_prompt(game, token)
    store_return(game_host_link_path(game.public_id, **(params.key?(:token) ? { token: token } : {})))
    return redirect_to(sign_in_path, status: :see_other) if request.post?

    render :sign_in
  end

  def claim!(game, token)
    if Game.claim!(game, Current.account, token)
      forget_host_cookie(game)
      redirect_to own_seat_target(game.reload), status: :see_other
    else
      answer(find_game) # lost a race: the same account is now the host (redirect), anyone else is a stranger
    end
  end

  def render_claim(game, token)
    @game = game
    @token = params.key?(:token) ? token : nil # on the cookie path no token enters the page
    render :show
  end
end
