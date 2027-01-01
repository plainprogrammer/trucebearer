# Cookies, verification, the stranger response and the rate-limit helpers for every game page.
# See docs/behavior/access.md, "Seat tokens and cookies", and docs/behavior/secrecy.md, "The stranger response".
#
# Included by the application controller. Its methods are private helpers of the controllers: they decide who is the host
# (`host?`), which seat a request holds (`seat_of`), what a request without a right is shown (`stranger!`), and the cookie and
# client-key rules the pages share. All of its methods are private, so this reference documents the module and its constants only; the methods are described by the comments above them in the source. A request is never trusted from a cookie alone; every answer is the same for a stranger.
module GameAccess
  extend ActiveSupport::Concern

  included do
    helper_method :orders_path_for, :picker_path_for, :own_seat_target
    # A retirement that landed after a host's request passed its page's checks: the model wrote nothing, and the answer is the one for an
    # over game. A seat's writes rescue it themselves, to say that nothing was saved or sent.
    rescue_from(Game::Retired) { game_over! }
    # A host's write whose account stopped hosting the game after the page's checks (the account was deleted, or the game was
    # reassigned): nothing was written, and the answer is a stranger's.
    rescue_from(Game::NotHost) { stranger!(@game) }
  end

  # The kinds of cookie a game page may hold (a host cookie now only proves a claim).
  KINDS = %i[host seat].freeze
  # The shape of a game's public id as it appears in a path and in a cookie name: 12 letters and digits.
  PUBLIC_ID_SHAPE = /\A[A-Za-z0-9]{12}\z/

  private

  def cookie_name(kind, public_id) = "#{kind}_#{public_id}"

  # For the seat cookie only: remember(:seat, ...). A host is a signed-in account now, so nothing stores a host_ cookie any more.
  # Signed, permanent, httponly and lax. Secure when force_ssl is on or in production, which sets it.
  def remember(kind, game, token)
    cookies.signed.permanent[cookie_name(kind, game.public_id)] =
      { value: token, httponly: true, same_site: :lax, secure: !!(Rails.configuration.force_ssl || Rails.env.production?) }
  end

  def find_game = Game.find_by(public_id: params[:public_id])

  # The one access check of a host: the signed-in account is the game's host account. A host link or a host cookie never
  # grants this; it only proves a claim (cookie_proof).
  def host?(game) = Current.account.present? && game.host_account_id == Current.account.id

  # The token a valid host_<id> cookie holds, or nil: the cookie is still a claim proof only while the game is claimable
  # and the token matches. This is the one reader of that cookie besides the home list.
  def cookie_proof(game)
    token = cookies.signed[cookie_name(:host, game.public_id)]
    token if token.present? && game.claimable? && game.host_token?(token)
  end

  # The one proof of a claim (docs/behavior/access.md, "Playtest games and claiming"), as the token it proves, or nil. A present token parameter is the only proof
  # considered, so a blank, array or hash token is a wrong one even beside a valid cookie; with none, a valid host_ cookie is the proof.
  def claim_proof(game)
    return nil unless game&.claimable?

    if params.key?(:token)
      token = params[:token]
      return token.is_a?(String) && game.host_token?(token) ? token : nil
    end

    cookie_proof(game)
  end

  def forget_host_cookie(game) = cookies.delete(cookie_name(:host, game.public_id))

  # The seat this request's cookie names, and nothing else. The cleanup of a cookie that fails verification (stranger!) and the claim
  # route read it, because neither may be answered by the account.
  def cookie_seat_of(game)
    token = cookies.signed[cookie_name(:seat, game.public_id)]
    token.present? ? game.seat_for(token) : nil
  end

  # The cookie's seat, else the seat this request's signed-in account holds in the game. A valid cookie always wins, so a
  # browser behaves as before and the account only adds a way in. Nothing is stored or set: the access lasts as long as the session.
  def seat_of(game)
    cookie_seat_of(game) || (Current.account && game.seats.to_a.find { |seat| seat.account_id == Current.account.id })
  end

  # The one answer for every request that has no right to a page (docs/behavior/secrecy.md, "The stranger response"). A presented cookie is deleted only
  # when it fails verification for that id; an unknown game counts as a failure. A cookie that verifies is kept. A host_ cookie
  # verifies only while it is still a claim proof.
  def stranger!(game = nil)
    @step_in = @stepped_in_page = nil # a stranger page is one answer for everyone: no bar
    public_id = request.path_parameters[:public_id].to_s # the path's id only: a query could name any game on a page that has none
    KINDS.each do |kind|
      # A path id that is not a public id never names a cookie of ours, and Rack refuses odd cookie names.
      next unless public_id.match?(PUBLIC_ID_SHAPE)

      name = cookie_name(kind, public_id)
      next if cookies[name].nil?

      valid = game && (kind == :host ? cookie_proof(game) : cookie_seat_of(game))
      cookies.delete(name) unless valid
    end
    render "strangers/show", status: :not_found
  end

  def require_host
    @game = find_game
    return stranger!(@game) unless @game && host?(@game)

    load_step_in(@game)
  end

  # A phase number is digits with no leading zero. Anything else, or a number the game doesn't have, is nil (docs/behavior/phase-lifecycle.md, "Phases").
  def find_phase(game)
    number = params[:number].to_s
    number.match?(/\A[1-9][0-9]*\z/) ? game.phases.find_by(number: number.to_i) : nil
  end

  # The seat a seat-scoped page acts for. On an own URL it is the cookie's seat. On a stepped-in URL (a :power in the path, never
  # in the query) it is the seat the host's active step-in names.
  def require_seat
    @game = find_game
    power = request.path_parameters[:power]
    @seat = @game && (power ? stepped_in_seat(@game, power) : seat_of(@game))
    return stranger!(@game) unless @seat
    return if power || send_to_step_in(@game, @seat)

    load_step_in(@game)
  end

  # The one answer to a request for something an over game no longer has (an order, a reveal, a step-in, an edit, a reissue): the host
  # page, which is never a page that redirects back. The page draws the game-over line itself, with the winner or
  # without one, so no flash is added: the table would read the same news twice. Who hosts is asked again first: a deletion that
  # retired the game mid-request is found by the page's own check, and a former host gets the stranger's answer.
  def game_over!(game = @game)
    return stranger!(game) unless Current.account && Game.hosted_now?(game.id, Current.account.id)

    redirect_to game_host_path(game.public_id), status: :see_other
  end

  # A browser signed in as the game's host account (host?) and holding a seat other than the host's own is not that seat: it is sent to that seat's step-in
  # confirmation for the open phase, and the foreign seat cookie goes. True when it redirected.
  def send_to_step_in(game, seat)
    return false unless host?(game) && seat != game.host_seat
    # Asked again before the cookie goes: a hand-over since the request began moves the host's own seat, and would make the
    # former host's own cookie look like someone else's.
    return false unless Game.hosted_now?(game.id, Current.account.id)

    cookies.delete(cookie_name(:seat, game.public_id))
    open = game.open_phase
    if open
      redirect_to game_step_in_path(game.public_id, seat.power, open.number), status: :see_other
    else
      game_over!(game) # an over game has no step-in to confirm
    end
    true
  end

  def step_in_cookie_name(public_id) = "step_in_#{public_id}"

  # Signed, httponly, lax, and no expiry: a session cookie. The value is the row's id and nothing else.
  def remember_step_in(game, row)
    cookies.signed[step_in_cookie_name(game.public_id)] =
      { value: row.id, httponly: true, same_site: :lax, secure: !!(Rails.configuration.force_ssl || Rails.env.production?) }
  end

  # The active step-in of this request, or nil: the signed-in account is the host (host?), the cookie verifies and names a row, the row is of this
  # game and still active. A row made while its seat was unheld ends when the seat becomes held, so the host cannot
  # read the orders of a player they handed the seat to. It never raises and never sets or deletes the cookie.
  def active_step_in(game)
    return nil unless host?(game) && !game.retired?

    id = cookies.signed[step_in_cookie_name(game.public_id)]
    row = id.is_a?(Integer) ? StepIn.includes(:phase, :seat).find_by(id: id) : nil
    row if row && row.phase.game_id == game.id && row.seat.game_id == game.id && row.active? && !row.seat.became_held_after?(row.created_at)
  end

  # Sets @step_in, which the layout draws the bar from, for a verified host.
  def load_step_in(game) = (@step_in = active_step_in(game))

  # The seat of a stepped-in URL: the host's active step-in is for this power, or nil.
  def stepped_in_seat(game, power)
    row = active_step_in(game)
    return nil unless row && row.seat.power == power

    @step_in = row
    @stepped_in_page = true
    row.seat
  end

  # Where "your own seat" is: the seat page, or the host page when this browser holds no seat of its own.
  # The host's own seat counts, not a foreign seat cookie, which is sent to the step-in confirmation (docs/behavior/orders.md, "Stepping into a seat").
  def own_seat_target(game = @game) = seat_of(game) == game.host_seat ? game_path(game.public_id) : game_host_path(game.public_id)

  # The order screen's address for the seat this page acts for: the own URL, or the stepped-in one.
  # The partials pass their own `game` (the style guide has no @game); a page's own game is the default.
  def orders_path_for(number, game = @game)
    return game_seat_orders_path(game.public_id, number) unless @stepped_in_page

    game_step_in_orders_path(game.public_id, @seat.power, number)
  end

  def picker_path_for(number, province, game: @game, **query)
    return game_order_picker_path(game.public_id, number, province, **query) unless @stepped_in_page

    game_step_in_picker_path(game.public_id, @seat.power, number, province, **query)
  end

  def too_many_tries = render("strangers/too_many", status: :too_many_requests)

  # IPv4 by address, IPv6 by its first 64 bits (docs/behavior/secrecy.md, "Guessing is slowed down"). An IPv4-mapped IPv6 address counts as its IPv4 address.
  def client_key
    address = IPAddr.new(request.remote_ip)
    address = address.native
    address.ipv6? ? address.mask(64).to_s : address.to_s
  rescue IPAddr::InvalidAddressError
    request.remote_ip.to_s
  end
end
