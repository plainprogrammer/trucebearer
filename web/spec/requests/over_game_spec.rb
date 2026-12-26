require "rails_helper"
require_relative "../support/results_fixtures"

# A game with no open phase is over, and every page and write that needs an open
# phase answers without a loop or an error. The game is made over by revealing a won fall through the real engine.
RSpec.describe "A game that is over", type: :request do
  include ResultsFixtures

  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "germany") } # the host holds Germany, who wins
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:host) { created.session }
  let!(:england_and_token) { game.take_seat!("england") }
  let(:england) { england_and_token.first }
  let(:england_phone) { open_session.tap { |phone| phone.get "/games/#{id}/seat-link", params: { token: england_and_token.last } } }
  let(:centers) { RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym) }
  let(:sentence) { "Game over: Germany won with 18 supply centers" }
  let(:results_path) { "/games/#{id}/phases/1/results" }

  def win!(owned = centers) = reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: owned.to_h { |c| [ c, :germany ] })

  def page(session = host) = Nokogiri::HTML5(session.response.body)

  def banners(session = host) = page(session).css(".banner").map { |banner| banner.text.squish }

  # The host page, after a redirect to an over game, says the game is over once: its own Game over line, and no second banner for the
  # same news (a winner's line carries the sentence; the flash would repeat it).
  def expect_said_once(session = host)
    text = page(session).text.squish
    expect(text.scan(sentence).size).to eq(1)
    expect(text).not_to include("The game is over.")
    expect(page(session).css("[data-game-over]").size).to eq(1)
  end

  # Follows redirects for at most three hops and returns the paths visited, so a loop fails the example instead of hanging it.
  def follow(session)
    paths = [ URI(session.request.url).path ]
    3.times do
      break unless session.response.redirect?

      session.follow_redirect!
      paths << URI(session.request.url).path
    end
    expect(session.response).not_to be_redirect, "still redirecting after three hops: #{paths.inspect}"
    expect(session.response.status).to be < 500
    paths
  end

  def signed(name, value)
    request = ActionDispatch::Request.new(Rails.application.env_config.dup)
    request.cookie_jar.signed[name] = value
    request.cookie_jar[name]
  end

  describe "the pages that say who won" do
    before { win! }

    it "is over, with no open phase" do
      expect([ game.over?, game.open_phase ]).to eq([ true, nil ])
    end

    it "shows the sentence, and no order, reveal, edit or status control, on the seat page" do
      host.get "/games/#{id}"

      expect(host.response).to have_http_status(:ok)
      expect(page.text.squish).to include(sentence)
      expect(page.css("[data-game-over]").size).to eq(1)
      expect(page.css(".submit-bar, #seat-status, #enter-orders")).to be_empty
      expect(host.response.body).not_to include("Enter orders")
      expect(host.response.body).not_to include("Who has submitted")
    end

    it "shows the sentence, and no reveal, edit, status or step-in control, on the host page" do
      host.get "/games/#{id}/host"

      expect(host.response).to have_http_status(:ok)
      expect(page.text.squish).to include(sentence)
      expect(page.css("[data-game-over]").size).to eq(1)
      expect(page.css(".submit-bar, #seat-status")).to be_empty
      %w[Reveal\ orders Edit\ the\ board Who\ has\ submitted Step\ in Reissue\ seat].each do |words|
        expect(host.response.body).not_to include(words)
      end
      expect(page.css("a").map { |a| a["href"] }.grep(%r{/reveal|/position|/step-in|/reissue})).to be_empty
    end

    it "shows the sentence above the rows of the last results page, for a seat and for the host" do
      host.get results_path
      expect(page.text.squish).to include(sentence)
      expect(page.css("[data-game-over]").size).to eq(1)

      host.get "/games/#{id}/host/phases/1/results"
      expect(page.text.squish).to include(sentence)
      expect(page.css("[data-game-over]").size).to eq(1)
    end

    # Only the results stream, under the name of this ending: a numbered name would have the page refreshed on every load.
    it "subscribes the seat page and the host page to the results stream alone, under the name of this ending" do
      [ "/games/#{id}", "/games/#{id}/host" ].each do |path|
        host.get path
        names = page.css("turbo-cable-stream-source").map { |source| Turbo.signed_stream_verifier.verified(source["signed-stream-name"]) }
        expect(names).to eq([ "results:#{id}:over:#{game.phases.last.revealed_at.to_i}" ]), path
      end
    end

    it "says nothing of a winner for a game that has no open phase and no winner (an older build)" do
      game.phases.last.update_columns(adjudication: RulesEngine.adjudicate(rules_position(units: [], season: "fall", phase: "movement"), []))
      host.get "/games/#{id}"

      expect(host.response).to have_http_status(:ok)
      expect(page.text).not_to include("Game over: ")
      expect(page.text).to include("The game is over.")
    end
  end

  describe "a redirect to a game with no winner" do
    it "reads the game-over sentence once on the host page" do
      win!
      game.phases.last.update_columns(adjudication: RulesEngine.adjudicate(rules_position(units: [], season: "fall", phase: "movement"), []))
      host.get "/games/#{id}/host/phases/1/reveal"
      follow(host)

      expect(page.text.squish.scan("The game is over.").size).to eq(1)
      expect(page.css("[data-game-over]").size).to eq(1)
    end
  end

  describe "the winner's count" do
    it "counts a center captured that fall (the count is the step's, not the stored result's)" do
      owned = centers.first(17)
      spare = (RulesEngine.supply_centers.map(&:to_sym) - owned).first
      reveal_position!(game, units: [ [ :germany, :army, spare ] ], orders: [], season: "fall", phase: "retreat",
                             ownership: owned.to_h { |c| [ c, :germany ] })

      expect(game.over?).to be(true)
      host.get "/games/#{id}"
      expect(page.text.squish).to include(sentence)
    end
  end

  describe "every request that needs an open phase" do
    before { win! }

    it "sends a seat's order screen and picker to the results" do
      %w[orders orders/lon].each do |tail|
        england_phone.get "/games/#{id}/phases/1/#{tail}"
        expect(england_phone.response).to have_http_status(:see_other), tail
        expect(follow(england_phone)).to eq([ "/games/#{id}/phases/1/#{tail}", results_path ]), tail
        expect(england_phone.response).to have_http_status(:ok)
      end
    end

    it "refuses an orders PUT with the 409 page, whose link goes to the results and never to itself, and saves nothing" do
      expect { england_phone.put "/games/#{id}/phases/1/orders", params: { orders: { "lon" => "{}" } } }.not_to change(SavedOrder, :count)

      expect(england_phone.response).to have_http_status(:conflict)
      link = page(england_phone).css("a.button").find { |a| a.text == "See the results" }
      expect(link["href"]).to eq(results_path)
      expect(page(england_phone).css("a").map { |a| a["href"] }).not_to include("/games/#{id}/phases/1/orders")
    end

    it "sends the reveal page and its POST to the host page with the game-over banner, and reveals nothing" do
      host.get "/games/#{id}/host/phases/1/reveal"
      expect(host.response).to have_http_status(:see_other)
      expect(follow(host)).to eq([ "/games/#{id}/host/phases/1/reveal", "/games/#{id}/host" ])
      expect_said_once

      expect { host.post "/games/#{id}/host/phases/1/reveal" }.not_to change { [ Phase.count, game.phases.last.reload.revealed_at ] }
      expect(follow(host)).to eq([ "/games/#{id}/host/phases/1/reveal", "/games/#{id}/host" ])
      expect_said_once
    end

    it "sends the step-in confirmation and its POST to the host page, and records no step-in" do
      host.get "/games/#{id}/host/seats/england/phases/1/step-in"
      expect(follow(host)).to eq([ "/games/#{id}/host/seats/england/phases/1/step-in", "/games/#{id}/host" ])
      expect_said_once

      expect { host.post "/games/#{id}/host/seats/england/phases/1/step-in" }.not_to change(StepIn, :count)
      expect(follow(host)).to eq([ "/games/#{id}/host/seats/england/phases/1/step-in", "/games/#{id}/host" ])
    end

    it "gives a stepped-in orders URL no screen: a step-in ends with its phase, so the host gets the stranger page and no loop" do
      host.get "/games/#{id}/host/seats/england/phases/1/orders"
      expect(host.response).to have_http_status(:not_found)

      host.put "/games/#{id}/host/seats/england/phases/1/orders", params: { orders: { "lon" => "{}" } }
      expect(host.response).to have_http_status(:not_found)
    end

    it "sends the reissue page and its POST to the host page, and changes no seat" do
      digest = england.reload.token_digest
      host.get "/games/#{id}/host/seats/england/reissue"
      expect(follow(host)).to eq([ "/games/#{id}/host/seats/england/reissue", "/games/#{id}/host" ])
      expect_said_once

      expect { host.post "/games/#{id}/host/seats/england/reissue" }.not_to change { [ Reissue.count, england.reload.token_digest ] }
      expect(england.token_digest).to eq(digest)
      expect(follow(host)).to eq([ "/games/#{id}/host/seats/england/reissue", "/games/#{id}/host" ])
    end

    it "refuses Game#reissue_seat! and Game#edit_position! with Game::Over when there is no open phase" do
      expect { game.reissue_seat!(england) }.to raise_error(Game::Over)
      expect { game.edit_position!(1, { "action" => "date_set", "to_season" => "spring", "to_year" => 1902 }) }.to raise_error(Game::Over)
    end

    it "sends the position editor's pages and a PATCH to the host page, and changes nothing" do
      before = [ game.phases.last.reload.position, PositionEdit.count ]
      host.get "/games/#{id}/host/phases/1/position"
      expect(follow(host)).to eq([ "/games/#{id}/host/phases/1/position", "/games/#{id}/host" ])
      expect_said_once

      %w[owners date units/new].each do |tail|
        host.get "/games/#{id}/host/phases/1/position/#{tail}"
        expect(follow(host)).to eq([ "/games/#{id}/host/phases/1/position/#{tail}", "/games/#{id}/host" ]), tail
      end
      host.patch "/games/#{id}/host/phases/1/position/units/ber", params: { unit: { power: "france" } }
      expect(follow(host)).to eq([ "/games/#{id}/host/phases/1/position/units/ber", "/games/#{id}/host" ])
      host.put "/games/#{id}/host/phases/1/position/date", params: { date: { season: "spring", year: "1902" } }
      expect(follow(host)).to eq([ "/games/#{id}/host/phases/1/position/date", "/games/#{id}/host" ])
      expect([ game.phases.last.reload.position, PositionEdit.count ]).to eq(before)
    end

    it "keeps an unknown phase number a stranger, and does not say a game is over to a stranger" do
      host.get "/games/#{id}/host/phases/9/reveal"
      expect(host.response).to have_http_status(:not_found)
      open_session.tap { |s| s.get "/games/#{id}/host/phases/1/reveal" }.then { |s| expect(s.response).to have_http_status(:not_found) }
    end

    it "sends the host browser that holds a foreign seat cookie to the host page, and deletes that cookie" do
      phone = sign_in_session(created.account).first
      phone.cookies["seat_#{id}"] = signed("seat_#{id}", england_and_token.last)
      phone.get "/games/#{id}"

      expect(phone.response).to have_http_status(:see_other)
      expect(URI(phone.response.location).path).to eq("/games/#{id}/host")
      expect(phone.cookies["seat_#{id}"].to_s).to be_empty
      expect(follow(phone)).to eq([ "/games/#{id}", "/games/#{id}/host" ])
    end

    it "keeps the seat link of a seat that is not the host's from the host browser: the host page, and nothing stored" do
      before = host.cookies["seat_#{id}"]
      host.get "/games/#{id}/seat-link", params: { token: england_and_token.last }

      expect(host.response).to have_http_status(:found).or have_http_status(:see_other)
      expect(follow(host)).to eq([ "/games/#{id}/seat-link", "/games/#{id}/host" ])
      expect(host.cookies["seat_#{id}"]).to eq(before)
      expect_said_once
    end

    it "still lets a seat's own phone open its seat link, and shows it the sentence" do
      england_phone.get "/games/#{id}"
      expect(england_phone.response).to have_http_status(:ok)
      expect(page(england_phone).text.squish).to include(sentence)
      expect(page(england_phone).css(".submit-bar, #seat-status")).to be_empty
    end

    it "transmits no status snapshot after the winning reveal (the channel catch-up)" do
      expect(game.seat_status_message).to be_nil
      expect(Turbo::StreamsChannel).not_to receive(:broadcast_stream_to)
      game.broadcast_seat_status
    end
  end

  describe "the home page" do
    before { win! }

    it "lists the game for a browser with a seat cookie, with the last phase's header" do
      england_phone.get "/"

      card = page(england_phone).at_css("a.game-card")
      expect(card["href"]).to eq("/games/#{id}")
      expect(card.at_css(".phase-header__title").text).to eq(game.phases.last.title)
    end

    it "lists the over game to a browser signed in as the host that holds no cookie of the game, as a card to the host page" do
      phone = sign_in_session(created.account).first
      phone.get "/"

      expect(page(phone).css("a.game-card").map { |card| card["href"] }).to eq([ "/games/#{id}/host" ])
    end

    it "reads the latest phase of each held game in one query, over-game or not" do
      other = Game.start!(host: host_account, power: "france")
      sql = []
      counter = ->(*, payload) { sql << payload[:sql] if payload[:name] != "SCHEMA" && payload[:sql].match?(/FROM "(?:games|seats|phases)"/) }
      phone = created.session
      phone.get "/games/#{other.game.public_id}/seat-link", params: { token: other.seat_token }
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { phone.get "/" }

      expect(page(phone).css("a.game-card").size).to eq(2)
      # Three for the cookies' games, seats and phases, plus two more for a signed-in account's own games and their seats,
      # plus the games of its claimed seats (none here, so no seats query); the phases are still read in one query for every
      # game of all the sources.
      expect(sql.count { |query| query.include?('FROM "phases"') }).to eq(1), sql.join("\n")
      expect(sql.size).to be <= 6, sql.join("\n")
    end
  end

  describe "what the reveal's banner says" do
    def stage(owned)
      game.open_phase.update_columns(position: rules_position(units: [], ownership: owned.to_h { |c| [ c, :germany ] }, season: "fall", phase: "retreat"))
      host.post "/games/#{id}/host/phases/1/reveal"
      host.follow_redirect!
    end

    it "names the phase revealed and who won, when the reveal ends the game" do
      stage(centers)

      expect(game.over?).to be(true)
      expect(banners).to include("Fall 1901 · Retreat was revealed. The game is over: Germany won.")
    end

    it "names the phase revealed and the phase it opened, when the game goes on" do
      stage(centers.first(17))

      expect(game.over?).to be(false)
      expect(banners).to include("Fall 1901 · Retreat was revealed. It is now #{game.open_phase.title}.")
    end
  end

  describe "a fall that does not win" do
    it "opens the next phase when the leading power ends the fall with 17 centers" do
      win!(centers.first(17))

      expect(game.over?).to be(false)
      expect(game.victory).to be_nil
      host.get "/games/#{id}/host"
      expect(page.text).not_to include("Game over")
      expect(page.text).to include("Reveal orders")
    end
  end
end
