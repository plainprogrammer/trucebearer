require "rails_helper"

# Spec 043 Story 3: hosting is the account. Every host-only route gives the account its page and every other browser the one
# stranger 404 (spec 021 AC-5.5), and a cookie, a link or a step-in never grants a right.
RSpec.describe "Hosting is the account", type: :request do
  HOST_ONLY = [
    [ :get, "/games/%{id}/host" ], [ :get, "/games/%{id}/host/close" ], [ :post, "/games/%{id}/host/close" ],
    [ :get, "/games/%{id}/host/seats/england/reissue" ], [ :post, "/games/%{id}/host/seats/england/reissue" ],
    [ :get, "/games/%{id}/host/seats/england/qr" ],
    [ :get, "/games/%{id}/host/seats/france/phases/1/step-in" ], [ :post, "/games/%{id}/host/seats/france/phases/1/step-in" ],
    [ :delete, "/games/%{id}/host/seats/france/step-in" ],
    [ :get, "/games/%{id}/host/seats/france/phases/1/orders" ], [ :put, "/games/%{id}/host/seats/france/phases/1/orders" ],
    [ :get, "/games/%{id}/host/seats/france/phases/1/orders/par" ],
    [ :post, "/games/%{id}/host/phases/1/board-flags/1/dismiss" ], [ :get, "/games/%{id}/host/phases/1/results" ],
    [ :get, "/games/%{id}/host/phases/1/reveal" ], [ :post, "/games/%{id}/host/phases/1/reveal" ],
    [ :get, "/games/%{id}/host/phases/1/reopen" ], [ :post, "/games/%{id}/host/phases/1/reopen" ],
    [ :get, "/games/%{id}/host/phases/1/draw" ], [ :post, "/games/%{id}/host/phases/1/draw" ],
    [ :get, "/games/%{id}/host/phases/1/position" ], [ :get, "/games/%{id}/host/phases/1/position/units/new" ],
    [ :post, "/games/%{id}/host/phases/1/position/units" ], [ :get, "/games/%{id}/host/phases/1/position/units/lon" ],
    [ :patch, "/games/%{id}/host/phases/1/position/units/lon" ], [ :delete, "/games/%{id}/host/phases/1/position/units/lon" ],
    [ :get, "/games/%{id}/host/phases/1/position/owners" ], [ :put, "/games/%{id}/host/phases/1/position/owners" ],
    [ :get, "/games/%{id}/host/phases/1/position/date" ], [ :put, "/games/%{id}/host/phases/1/position/date" ]
  ].freeze

  around do |example|
    original = ENV["TRUCEBEARER_PASSPHRASE"]
    original_forgery = ActionController::Base.allow_forgery_protection
    ENV.delete("TRUCEBEARER_PASSPHRASE")
    example.run
  ensure
    ENV["TRUCEBEARER_PASSPHRASE"] = original
    ActionController::Base.allow_forgery_protection = original_forgery
  end

  # The answer for a game that does not exist, to the same browser: what every stranger must get (spec 021 AC-5.5). It is the
  # same browser, not a cookie-less one, because a signed-in page draws "Account" where a signed-out page draws "Sign in", which says
  # nothing of the game. A cookie-less browser (no argument) is the baseline of the signed-out kinds.
  def unknown_answers(browser = nil)
    HOST_ONLY.to_h do |verb, template|
      session = browser || open_session
      session.public_send(verb, format(template, id: GameFlow::MISSING_ID))
      [ [ verb, template ], comparable(session.response, GameFlow::MISSING_ID) ]
    end
  end

  def state(game) = [ Game.count, Seat.count, SavedOrder.count, Submission.count, StepIn.count, Reissue.count, game.reload.current_phase.revealed_at, game.host_account_id, game.host_token_digest ]

  def expect_all_stranger(session, id, label)
    baseline = unknown_answers(session)
    game = Game.find_by!(public_id: id)
    before = state(game)
    HOST_ONLY.each do |verb, template|
      session.public_send(verb, format(template, id: id))
      expect(comparable(session.response, id)).to eq(baseline.fetch([ verb, template ])), "#{label}: #{verb} #{template}"
    end
    expect(state(game)).to eq(before), "#{label} changed something"
  end

  it "answers every host-only route with the stranger 404 to five kinds of browser, and writes nothing (AC-3.2, AC-5.4, AC-8.4)" do
    created = create_game
    id = created.game.public_id
    legacy = legacy_game(power: "england")
    strangers = {
      [ "signed out", id ] => open_session,
      [ "another account", id ] => sign_in_session(make_account(email: "bob@example.org")).first,
      [ "the host's own seat cookie only", id ] => seat_only_session(created),
      [ "a valid legacy host cookie only", legacy.game.public_id ] => legacy_cookie_session(legacy),
      [ "a step-in cookie only", id ] => step_in_cookie_only_session(created)
    }
    cookie_less = unknown_answers
    strangers.each do |(label, game_id), session|
      expect_all_stranger(session, game_id, label)
      expect(unknown_answers(session)).to eq(cookie_less) unless label == "another account"
    end
  end

  it "also gives a signed-in legacy host cookie holder the stranger 404 on every host-only route (AC-5.4)" do
    legacy = legacy_game(power: "england")
    phone = legacy_cookie_session(legacy)
    sign_in_session(make_account(email: "bob@example.org"), session: phone)

    expect_all_stranger(phone, legacy.game.public_id, "a signed-in legacy cookie")
  end

  it "gives the host account its pages (AC-3.1)" do
    created = create_game
    id = created.game.public_id
    %w[host host/close host/phases/1/reveal host/phases/1/position host/seats/england/reissue].each do |path|
      created.session.get "/games/#{id}/#{path}"
      expect(created.session.response).to have_http_status(:ok), path
    end
  end

  it "gives the host the pages from any phone it signs in on (AC-3.4)" do
    created = create_game
    id = created.game.public_id
    phone, = sign_in_session(created.account)
    phone.get "/games/#{id}/host"

    expect(phone.response).to have_http_status(:ok)
  end

  describe "signing out and in (AC-3.3)" do
    it "makes every host-only route the stranger 404 at once and signing in again restores them" do
      created = create_game
      id = created.game.public_id
      phone = created.session
      phone.get "/games/#{id}/host"
      expect(phone.response).to have_http_status(:ok)

      phone.delete "/session"
      expect(phone.response).to have_http_status(:see_other)
      expect_all_stranger(phone, id, "signed out")

      sign_in_session(created.account, session: phone)
      phone.get "/games/#{id}/host"
      expect(phone.response).to have_http_status(:ok)
    end

    it "makes every host-only route the stranger 404 when the session row is gone or expired" do
      created = create_game
      id = created.game.public_id
      phone, row, = sign_in_session(created.account)
      row.destroy!
      expect_all_stranger(phone, id, "an ended session")

      phone, row, = sign_in_session(created.account)
      row.update_columns(last_seen_at: (Session::LIFETIME + 1.day).ago)
      expect_all_stranger(phone, id, "an expired session")
    end
  end

  describe "another account (AC-3.4)" do
    it "hosts its own game and is a stranger on the first" do
      first = create_game
      second = create_game
      first_id = first.game.public_id
      second_id = second.game.public_id

      second.session.get "/games/#{second_id}/host"
      expect(second.session.response).to have_http_status(:ok)
      second.session.get "/games/#{first_id}/host"
      expect(second.session.response).to have_http_status(:not_found)
      first.session.get "/games/#{second_id}/host"
      expect(first.session.response).to have_http_status(:not_found)
    end
  end

  describe "the step-in cookie (AC-3.5)" do
    let(:created) { create_game(power: "germany") }
    let(:id) { created.game.public_id }

    before do
      created.game.take_seat!("france")
      created.session.post "/games/#{id}/host/seats/france/phases/1/step-in"
      expect(created.session.response).to have_http_status(:see_other)
    end

    it "does nothing when the session ends, works again after signing in, and is nothing to a signed-out copy" do
      phone = created.session
      screen = "/games/#{id}/host/seats/france/phases/1/orders"
      phone.get screen
      expect(phone.response).to have_http_status(:ok)

      phone.cookies.delete("account_session")
      phone.get screen
      expect(phone.response).to have_http_status(:not_found)

      sign_in_session(created.account, session: phone)
      phone.get screen
      expect(phone.response).to have_http_status(:ok)

      copy = open_session
      copy.cookies["step_in_#{id}"] = phone.cookies["step_in_#{id}"]
      copy.get screen
      expect(copy.response).to have_http_status(:not_found)
    end
  end

  describe "a host on a phone that holds another seat's cookie (AC-3.6)" do
    it "is sent to the step-in confirmation and the seat cookie is deleted" do
      created = create_game(power: "germany")
      id = created.game.public_id
      _france, token = created.game.take_seat!("france")
      phone = created.session
      phone.cookies["seat_#{id}"] = signed_cookie_value("seat_#{id}", token)

      phone.get "/games/#{id}"

      expect(redirect_path(phone)).to eq("/games/#{id}/host/seats/france/phases/1/step-in")
      expect(cookie_line(phone.response, "seat_#{id}")).to match(/expires=Thu, 01 Jan 1970/i)
    end

    it "stores nothing when a signed-in host opens a seat link" do
      created = create_game(power: "germany")
      id = created.game.public_id
      _france, token = created.game.take_seat!("france")
      phone = created.session

      expect { phone.get "/games/#{id}/seat-link", params: { token: token } }.not_to change { [ Seat.count, StepIn.count ] }
    end
  end

  describe "a host-only write without an account (AC-3.7)" do
    it "is refused without a CSRF token, and with one it is the stranger 404" do
      created = create_game
      id = created.game.public_id
      baseline_state = state(created.game)
      writes = HOST_ONLY.reject { |verb, _| verb == :get }

      phone = open_session
      phone.get "/sign-in"
      ActionController::Base.allow_forgery_protection = true
      writes.each do |verb, template|
        refused = begin
          phone.public_send(verb, format(template, id: id))
          phone.response.status == 422
        rescue ActionController::InvalidAuthenticityToken
          true
        end
        expect(refused).to be(true), "#{verb} #{template} without a token"
      end
      expect(state(created.game)).to eq(baseline_state)

      phone.get "/sign-in"
      token = Nokogiri::HTML5(phone.response.body).at_css("meta[name=csrf-token]")["content"]
      writes.each do |verb, template|
        phone.public_send(verb, format(template, id: id), params: { authenticity_token: token })
        expect(phone.response).to have_http_status(:not_found), "#{verb} #{template} with a token"
        expect(Nokogiri::HTML5(phone.response.body).at_css("h1").text).to eq("We can't find that page.")
      end
      expect(state(created.game)).to eq(baseline_state)
    end
  end

  describe "the routes of the host or a seat (AC-3.1, AC-3.2)" do
    let(:created) { create_game }
    let(:id) { created.game.public_id }

    def page(session) = Nokogiri::HTML5(session.response.body)

    it "shows the host controls to the host account holding the host's own seat, and not to a seat or a stranger" do
      created.session.get "/games/#{id}"
      expect(created.session.response).to have_http_status(:ok)
      expect(page(created.session).text).to include("Host controls")

      france, token = created.game.take_seat!("france")
      guest = open_session
      guest.get "/games/#{id}/seat-link", params: { token: token }
      guest.get "/games/#{id}"
      expect(guest.response).to have_http_status(:ok)
      expect(page(guest).text).not_to include("Host controls")
      expect(france.power).to eq("france")

      seat_only = seat_only_session(created)
      seat_only.get "/games/#{id}"
      expect(seat_only.response).to have_http_status(:ok)
      expect(page(seat_only).text).not_to include("Host controls")

      stranger = sign_in_session(make_account(email: "bob@example.org")).first
      stranger.get "/games/#{id}"
      expect(stranger.response).to have_http_status(:not_found)
    end

    it "gives the host account without a seat on this phone the stranger 404 on the game page" do
      phone = sign_in_session(created.account).first
      phone.get "/games/#{id}"

      expect(phone.response).to have_http_status(:not_found)
    end
  end
end
