# Helpers for request specs that need a game: creating one the way a host does, and comparing stranger responses
# (spec 021, ACs 1.8, 2.x, 5.x). Each helper works on an explicit integration session, so cookies never leak between phones.
module GameFlow
  PASSPHRASE = "open sesame".freeze
  MISSING_ID = "zzzzzzzzzzzz".freeze

  # The creator's account and its phone: the session holds the account_session cookie and the host's own seat cookie.
  Created = Struct.new(:game, :account, :session)

  # A fresh account signs in on a fresh phone, posts the new-game form and follows the redirect to the host page. The host is the
  # account (spec 043 D1), so no token comes back: only the game, the account and the session (which holds the account session
  # cookie and the host's own seat cookie). The passphrase is sent always: an instance with none set ignores it (spec 043 D2).
  def create_game(power: "england", host: nil, https: false, name: nil)
    account = make_account(email: unique_email)
    session = open_session
    session.host!(host) if host
    session.https! if https
    sign_in_session(account, session: session)
    session.post "/games", params: { passphrase: PASSPHRASE, power: power, name: name }.compact
    session.follow_redirect!
    Created.new(Game.order(:id).last, account, session)
  end

  def with_passphrase
    original = ENV["TRUCEBEARER_PASSPHRASE"]
    ENV["TRUCEBEARER_PASSPHRASE"] = PASSPHRASE
    yield
  ensure
    ENV["TRUCEBEARER_PASSPHRASE"] = original
  end

  # The conditions of AC-5.5, for one path suffix ("" for the player's page, "/host" for the host page). Each maps to the
  # comparable response for a game that exists and for one that does not. The fourth condition is the host page only.
  def stranger_responses(created, suffix:)
    game = created.game
    pairs = {
      "no cookie" => [ open_session, open_session ],
      "a junk cookie named for the id" => [ junk_session(game.public_id), junk_session(MISSING_ID) ],
      "a valid cookie of another game" => [ create_game.session ] * 2
    }
    pairs["the seat cookie on a host page"] = [ seat_only_session(created) ] * 2 if suffix == "/host"

    pairs.transform_values do |(for_existing, for_missing)|
      for_existing.get "/games/#{game.public_id}#{suffix}"
      existing = comparable(for_existing.response, game.public_id)
      for_missing.get "/games/#{MISSING_ID}#{suffix}"
      [ existing, comparable(for_missing.response, MISSING_ID) ]
    end
  end

  def junk_session(id)
    open_session.tap { |session| %w[host seat].each { |kind| session.cookies["#{kind}_#{id}"] = "junk" } }
  end

  # The host's own phone with the account session taken away, so only the host's own seat cookie is left. It is the same phone for
  # both requests, so both carry the same cookie. It changes the creator's session.
  def seat_only_session(created)
    created.session.tap { |session| session.cookies.delete("account_session") }
  end

  # A phone holding only the host cookie a playtest game's host held (spec 043 D5): a valid claim proof and never a right.
  def legacy_cookie_session(legacy)
    name = "host_#{legacy.game.public_id}"
    open_session.tap { |phone| phone.cookies[name] = signed_cookie_value(name, legacy.host_token) }
  end

  # The host records a step-in into France from a phone of its own (signed in as the host account, so it does not matter what became
  # of the creator's session), then only the raw step_in_<id> cookie is copied into a fresh phone: a signed-out copy of a real step-in
  # cookie (spec 043 AC-3.2, AC-3.5).
  def step_in_cookie_only_session(created)
    id = created.game.public_id
    created.game.take_seat!("france") unless created.game.seats.exists?(power: "france")
    host_phone = sign_in_session(created.account).first
    host_phone.post "/games/#{id}/host/seats/france/phases/1/step-in"
    name = "step_in_#{id}"
    raise "the step-in was not recorded" unless host_phone.cookies[name]

    open_session.tap { |phone| phone.cookies[name] = host_phone.cookies[name] }
  end
end

RSpec.configure { |config| config.include GameFlow, type: :request }
