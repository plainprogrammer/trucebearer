require "rails_helper"

# The claim page and the claim of a playtest game (spec 043 D3, D4, D5; ACs 4.1 to 4.8, 4.14, 4.15, 5.1, 5.3, 5.4).
RSpec.describe "Claiming a playtest game", type: :request do
  let(:ann) { make_account }
  let(:bob) { make_account(email: "bob@example.org") }
  let(:legacy) { legacy_game(power: "england") } # a Game with no host account and its token digest; responds to #game, #host_token
  let(:id) { legacy.game.public_id }
  let(:link) { "/games/#{id}/host-link" }

  def phone_for(account) = sign_in_session(account).first

  def page(phone) = Nokogiri::HTML5(phone.response.body)

  # What the stranger page is for a game that does not exist, asked the same way (spec 021 AC-5.5): the baseline every failure must equal.
  def unknown(verb, **params)
    Rails.cache.clear # the :links rate limit counts these requests too
    open_session.tap { |phone| phone.public_send(verb, "/games/#{GameFlow::MISSING_ID}/host-link", params: params) }
      .then { |phone| comparable(phone.response, GameFlow::MISSING_ID) }
  end

  def host_columns(game) = game.reload.attributes.values_at("host_account_id", "host_token_digest")

  it "shows a claim page naming the account and changes nothing, then claims on the button" do
    phone = phone_for(ann)
    phone.get link, params: { token: legacy.host_token }
    expect(phone.response).to have_http_status(:ok)
    expect(page(phone).text).to include("ann@example.org")
    expect(page(phone).at_css("input[name=token]")["value"]).to eq(legacy.host_token)
    expect(legacy.game.reload).to be_claimable

    phone.post link, params: { token: legacy.host_token }
    expect(redirect_path(phone)).to eq("/games/#{id}/host")
    expect(legacy.game.reload).to have_attributes(host_account_id: ann.id, host_token_digest: nil)
    phone.get "/games/#{id}/host"
    expect(phone.response).to have_http_status(:ok)
  end

  describe "the claim page (AC-4.1)" do
    it "is the same on a second visit, sets no cookie and writes nothing" do
      phone = phone_for(ann)
      before = [ host_columns(legacy.game), Game.count, Seat.count, Phase.count ]
      2.times do
        phone.get link, params: { token: legacy.host_token }

        expect(phone.response).to have_http_status(:ok)
        expect(cookie_lines(phone.response)).to be_empty
        expect(page(phone).at_css("h1").text).to eq("Claim this game")
        expect(page(phone).at_css("form[action='#{link}'][method=post] button").text).to eq("Claim this game")
      end
      expect([ host_columns(legacy.game), Game.count, Seat.count, Phase.count ]).to eq(before)
    end

    it "names the game by its name, or by its start date when it has none" do
      phone = phone_for(ann)
      phone.get link, params: { token: legacy.host_token }
      expect(page(phone).text).to include("the game that started").and include(legacy.game.created_at.strftime("%Y")) # no name: the start date

      legacy.game.update_columns(name: "Friday table")
      phone.get link, params: { token: legacy.host_token }
      expect(page(phone).text).to include("Friday table")
    end
  end

  describe "every failure of the proof is the stranger 404, signed in or not (AC-4.6)" do
    def failures
      claimed = legacy_game
      Game.assign_host!(claimed.game, bob)
      [
        [ "a wrong token", id, { token: Token.generate } ],
        [ "an empty token", id, { token: "" } ],
        [ "an array token", id, { token: [ legacy.host_token ] } ],
        [ "a hash token", id, { token: { a: legacy.host_token } } ],
        [ "no token and no cookie", id, {} ],
        [ "a game that is claimed", claimed.game.public_id, { token: claimed.host_token } ],
        [ "an unknown game", GameFlow::MISSING_ID, { token: legacy.host_token } ],
        [ "a malformed id", "short", { token: legacy.host_token } ]
      ]
    end

    %i[get post].each do |verb|
      it "answers #{verb.to_s.upcase} alike for a signed-out browser and for a signed-in one" do
        cases = failures
        phones = { "signed out" => open_session, "signed in" => phone_for(ann) }
        phones.each do |viewer, phone|
          cases.each do |label, game_id, params|
            Rails.cache.clear
            phone.public_send(verb, "/games/#{game_id}/host-link", params: params)
            expect(comparable(phone.response, game_id)).to eq(unknown(verb, **params)), "#{viewer}: #{label}"
            expect(phone.response).to have_http_status(:not_found), "#{viewer}: #{label}"
            expect(cookie_line(phone.response, "sign_in_return")).to be_nil, "#{viewer}: #{label}"
          end
        end
        expect(host_columns(legacy.game)).to eq([ nil, legacy.game.host_token_digest ])
        expect(legacy.game.reload).to be_claimable
      end
    end

    it "does not say that a cookie for a claimed game, a junk cookie or another game's cookie is almost right, and deletes it" do
      other = legacy_game
      Game.assign_host!(other.game, bob)
      [ [ "junk", "junk" ], [ "another game's", signed_cookie_value("host_#{GameFlow::MISSING_ID}", legacy.host_token) ] ].each do |label, value|
        phone = phone_for(ann)
        phone.cookies["host_#{id}"] = value
        phone.get link
        expect(phone.response).to have_http_status(:not_found), label
        expect(cookie_line(phone.response, "host_#{id}")).to match(/expires=Thu, 01 Jan 1970/i), label
      end

      stale = open_session # a valid-looking cookie of a game that has since been claimed (AC-5.3)
      name = "host_#{other.game.public_id}"
      stale.cookies[name] = signed_cookie_value(name, other.host_token)
      stale.get "/games/#{other.game.public_id}/host-link"
      expect(stale.response).to have_http_status(:not_found)
      expect(cookie_line(stale.response, name)).to match(/expires=Thu, 01 Jan 1970/i)
    end
  end

  describe "the game's own host account (AC-4.15, AC-4.3)" do
    let(:game) { Game.start!(host: ann, power: "england") }

    %i[get post].each do |verb|
      it "is sent to its host page by #{verb.to_s.upcase}, with any token or none" do
        phone = phone_for(ann)
        [ {}, { token: "wrong" }, { token: "" }, { token: [ "x" ] } ].each do |params|
          phone.public_send(verb, "/games/#{game.game.public_id}/host-link", params: params)

          expect(phone.response).to have_http_status(:see_other)
          expect(redirect_path(phone)).to eq("/games/#{game.game.public_id}/host")
        end
      end
    end

    it "is sent to its own seat page when the browser holds the host's own seat" do
      phone = phone_for(ann)
      phone.cookies["seat_#{game.game.public_id}"] = signed_cookie_value("seat_#{game.game.public_id}", game.seat_token)
      phone.get "/games/#{game.game.public_id}/host-link"
      expect(redirect_path(phone)).to eq("/games/#{game.game.public_id}")
    end

    it "is redirected, whatever the claimed game's old link or cookie, and a stale cookie stays and proves nothing (AC-5.3)" do
      claimed = legacy_game
      cookie_phone = legacy_cookie_session(claimed)
      Game.assign_host!(claimed.game, ann)
      sign_in_session(ann, session: cookie_phone)
      %i[get post].each do |verb|
        cookie_phone.public_send(verb, "/games/#{claimed.game.public_id}/host-link", params: { token: claimed.host_token })

        expect(redirect_path(cookie_phone)).to eq("/games/#{claimed.game.public_id}/host")
        expect(cookie_line(cookie_phone.response, "host_#{claimed.game.public_id}")).to be_nil
      end
      expect(cookie_phone.cookies["host_#{claimed.game.public_id}"]).to be_present
    end

    it "gives another account and a signed-out browser the 404 for a claimed game's link, and leaves the game alone (AC-4.3)" do
      phone_for(ann).post link, params: { token: legacy.host_token }
      before = host_columns(legacy.game)
      [ phone_for(bob), open_session ].each do |phone|
        %i[get post].each do |verb|
          phone.public_send(verb, link, params: { token: legacy.host_token })
          expect(phone.response).to have_http_status(:not_found)
        end
      end
      expect(host_columns(legacy.game)).to eq(before)
    end
  end

  describe "the cookie as a proof (AC-4.14, AC-5.1, AC-5.4)" do
    let(:phone) { legacy_cookie_session(legacy).tap { |p| sign_in_session(ann, session: p) } }

    it "keeps a valid cookie beside a wrong token and answers 404" do
      phone.get link, params: { token: Token.generate }

      expect(phone.response).to have_http_status(:not_found)
      expect(cookie_line(phone.response, "host_#{id}")).to be_nil # not deleted
      expect(phone.cookies["host_#{id}"]).to be_present
      phone.post link, params: { token: "" }
      expect(phone.response).to have_http_status(:not_found)
      expect(legacy.game.reload).to be_claimable

      phone.get link # and the cookie still proves a claim by itself
      expect(phone.response).to have_http_status(:ok)
    end

    it "claims by cookie, with no token in the page or form, and deletes the cookie" do
      phone.get link
      expect(phone.response).to have_http_status(:ok)
      expect(page(phone).at_css("input[name=token]")).to be_nil
      expect(phone.response.body).not_to include(legacy.host_token)
      expect(page(phone).text).to include("ann@example.org")

      phone.post link
      expect(redirect_path(phone)).to eq("/games/#{id}/host")
      expect(legacy.game.reload).to have_attributes(host_account_id: ann.id, host_token_digest: nil)
      expect(cookie_line(phone.response, "host_#{id}")).to match(/expires=Thu, 01 Jan 1970/i)
    end

    it "gives the cookie alone no host right, signed in or not, on any host page (AC-5.4)" do
      [ phone, legacy_cookie_session(legacy) ].each do |browser|
        browser.get "/games/#{id}/host"
        expect(browser.response).to have_http_status(:not_found)
      end
    end
  end

  describe "signed out, with the proof (AC-4.5, AC-5.2)" do
    it "says to sign in first, links to /sign-in, stores the claim path and no token reaches a header or the body" do
      phone = open_session
      phone.get link, params: { token: legacy.host_token }

      expect(phone.response).to have_http_status(:ok)
      expect(page(phone).at_css("a[href='/sign-in']")).to be_present
      expect(page(phone).at_css("form[action='#{link}']")).to be_nil
      expect(phone.response.body).not_to include(legacy.host_token)
      expect(phone.response.headers.to_h.values.join(" ")).not_to include(legacy.host_token)
      expect(decrypted_cookie_value(phone, "sign_in_return")).to eq("#{link}?token=#{legacy.host_token}")
      expect(cookie_lines(phone.response).map { |line| line[/\A[^=]+/] }).not_to include("host_#{id}", "seat_#{id}", "account_session")
      expect(legacy.game.reload).to be_claimable
    end

    it "stores the claim path alone, with no token, on the cookie path" do
      phone = legacy_cookie_session(legacy)
      phone.get link

      expect(phone.response).to have_http_status(:ok)
      expect(decrypted_cookie_value(phone, "sign_in_return")).to eq(link)
      expect(phone.response.body).not_to include(legacy.host_token)
    end

    it "answers the claim form's POST with a 303 to /sign-in, the same cookie, and claims nothing" do
      phone = open_session
      phone.post link, params: { token: legacy.host_token }

      expect(phone.response).to have_http_status(:see_other)
      expect(redirect_path(phone)).to eq("/sign-in")
      expect(decrypted_cookie_value(phone, "sign_in_return")).to eq("#{link}?token=#{legacy.host_token}")
      expect(legacy.game.reload).to be_claimable
    end
  end

  it "sets no return cookie on a failure, for a signed-in browser, or for the host" do
    phone = phone_for(ann)
    phone.get link, params: { token: legacy.host_token }
    expect(cookie_line(phone.response, "sign_in_return")).to be_nil
    phone.post link, params: { token: legacy.host_token }
    expect(cookie_line(phone.response, "sign_in_return")).to be_nil
    phone.get link, params: { token: legacy.host_token } # now the host: a redirect
    expect(cookie_line(phone.response, "sign_in_return")).to be_nil
    open_session.tap { |stranger| stranger.get link, params: { token: "wrong" } }.then do |stranger|
      expect(cookie_line(stranger.response, "sign_in_return")).to be_nil
    end
  end

  describe "two claims at once (AC-4.4)" do
    it "lets one account post twice: the first claims, the second is redirected to the host page" do
      phone = phone_for(ann)
      phone.post link, params: { token: legacy.host_token }
      expect(redirect_path(phone)).to eq("/games/#{id}/host")
      phone.post link, params: { token: legacy.host_token }
      expect(phone.response).to have_http_status(:see_other)
      expect(redirect_path(phone)).to eq("/games/#{id}/host")
      expect(legacy.game.reload.host_account_id).to eq(ann.id)
    end

    it "gives the account that sees the claim page first and posts second the 404" do
      first = phone_for(ann)
      second = phone_for(bob)
      second.get link, params: { token: legacy.host_token }
      expect(second.response).to have_http_status(:ok)

      first.post link, params: { token: legacy.host_token }
      second.post link, params: { token: legacy.host_token }

      expect(second.response).to have_http_status(:not_found)
      expect(legacy.game.reload.host_account_id).to eq(ann.id)
    end

    it "re-answers a claim that loses the race at the write: the stranger 404 to the other account, the redirect to the same one" do
      original = Game.method(:claim!)
      winner = ann
      allow(Game).to receive(:claim!) do |game, account, token|
        original.call(game, winner, token) # the other request's write lands first
        original.call(game, account, token)
      end

      phone = phone_for(bob)
      phone.post link, params: { token: legacy.host_token }
      expect(phone.response).to have_http_status(:not_found)
      expect(legacy.game.reload.host_account_id).to eq(ann.id)

      other = legacy_game
      winner = ann
      phone = phone_for(ann)
      phone.post "/games/#{other.game.public_id}/host-link", params: { token: other.host_token }
      expect(redirect_path(phone)).to eq("/games/#{other.game.public_id}/host")
    end
  end

  it "sends the headers of AC-4.7 on every answer" do
    phone = phone_for(ann)
    signed_out = open_session
    answers = [
      [ phone, :get, { token: legacy.host_token } ],
      [ signed_out, :get, { token: legacy.host_token } ],
      [ signed_out, :post, { token: legacy.host_token } ],
      [ open_session, :get, { token: "wrong" } ],
      [ phone, :post, { token: legacy.host_token } ],
      [ phone, :get, { token: legacy.host_token } ] # the host now: a redirect
    ]
    answers.each_with_index do |(browser, verb, params), index|
      browser.public_send(verb, link, params: params)
      headers = browser.response.headers
      expect(headers["Referrer-Policy"]).to eq("no-referrer"), "answer #{index}"
      expect(headers["Cache-Control"]).to include("no-store"), "answer #{index}"
    end

    fresh = legacy_game # the first game is claimed by now, so the meta tag is read on a fresh one
    phone.get "/games/#{fresh.game.public_id}/host-link", params: { token: fresh.host_token }
    expect(page(phone).at_css("meta[name=turbo-cache-control][content=no-cache]")).to be_present
    signed_out.get "/games/#{fresh.game.public_id}/host-link", params: { token: fresh.host_token }
    expect(page(signed_out).at_css("meta[name=turbo-cache-control][content=no-cache]")).to be_present
  end

  it "changes nothing but the host columns on a claim (AC-4.8)" do
    phone = phone_for(ann)
    seat_cookie = signed_cookie_value("seat_#{id}", legacy.seat_token)
    phone.cookies["seat_#{id}"] = seat_cookie
    game = legacy.game
    snapshot = lambda do
      [ game.reload.attributes.except("host_account_id", "host_token_digest"), Seat.order(:id).map(&:attributes), Phase.order(:id).map(&:attributes),
        SavedOrder.count, Submission.count, StepIn.count, Reissue.count ]
    end
    before = snapshot.call

    phone.post link, params: { token: legacy.host_token }

    expect(phone.response).to have_http_status(:see_other)
    expect(snapshot.call).to eq(before)
    expect(cookie_lines(phone.response)).to be_empty # no seat_ cookie written or deleted
    expect(phone.cookies["seat_#{id}"]).to eq(seat_cookie)
    expect(redirect_path(phone)).to eq("/games/#{id}") # the browser holds the host's own seat: the seat page
  end
end
