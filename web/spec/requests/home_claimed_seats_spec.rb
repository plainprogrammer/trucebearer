require "rails_helper"
require_relative "../support/rules_helpers"
require_relative "../support/results_fixtures"

# Spec 181: the home page lists the games the signed-in account holds a claimed seat in (spec 044), on a browser with no cookie of them.
RSpec.describe "Claimed seats on the home page", type: :request do
  include RulesHelpers
  include ResultsFixtures

  def page(phone) = Nokogiri::HTML5(phone.response.body)
  def hrefs(phone) = page(phone).css("a.game-card").map { |card| card["href"] }
  def card_text(phone, index = 0) = page(phone).css("a.game-card")[index].text.squish

  # The hrefs of the cards under one heading ("Your games" or "Claim your games"), in order.
  def section_hrefs(phone, heading)
    section = page(phone).css("section").find { |node| node.at_css("h2")&.text == heading }
    section ? section.css("a.game-card").map { |card| card["href"] } : []
  end

  let(:ann) { make_account(email: "ann@example.org") }
  let(:bob) { make_account(email: "bob@example.org") }

  # A game somebody else hosts, in which ann claimed France. Returns the game and the claimed seat.
  def claimed_game(account = ann, host: make_account(email: unique_email), power: "france")
    game = Game.start!(host: host, power: "england").game
    seat = game.take_seat!(power).first
    seat.claim_by(account)
    [ game, seat ]
  end

  # A browser with no cookie of any game, signed in as the account.
  def fresh_phone(account = ann) = sign_in_session(account).first

  # The statements on games, seats and phases that one home page makes.
  def game_queries(phone)
    sql = []
    counter = ->(*, payload) { sql << payload[:sql] if payload[:name] != "SCHEMA" && payload[:sql].match?(/FROM "(?:games|seats|phases)"/) }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { phone.get "/" }
    sql
  end

  describe "a new device finds the claimed game (Story 1)" do
    it "lists it as the account's seat, with no cookie and without the host line (AC-1.1)" do
      game, = claimed_game
      phone = fresh_phone
      phone.get "/"

      expect(hrefs(phone)).to eq([ "/games/#{game.public_id}" ])
      expect(card_text(phone)).to include("France").and include(game.current_phase.title)
      expect(card_text(phone)).not_to include("You host this game")
      expect(page(phone).at_css(".empty-state")).to be_nil
    end

    it "opens the seat page from the card, and the home page sets and deletes no game cookie (AC-1.2)" do
      game, = claimed_game
      phone = fresh_phone
      phone.get "/"
      expect(cookie_lines(phone.response).grep(/\A(?:host|seat|step_in)_/)).to be_empty

      phone.get hrefs(phone).first
      expect(phone.response).to have_http_status(:ok)
      expect(page(phone).at_css("h1").text).to include("You hold France")
    end

    it "lists nothing for a signed-out browser, another account, or a session ended elsewhere (AC-1.3)" do
      claimed_game
      mine = fresh_phone
      mine.get "/"
      expect(hrefs(mine).size).to eq(1)

      signed_out = open_session
      signed_out.get "/"
      expect(hrefs(signed_out)).to be_empty

      other = fresh_phone(bob)
      other.get "/"
      expect(hrefs(other)).to be_empty

      fresh_phone.delete "/session/others"
      mine.get "/"
      expect(hrefs(mine)).to be_empty
    end

    it "lists a game that is over, with its last phase's title (AC-1.4)" do
      game, = claimed_game
      reveal_position!(game, units: [], orders: [])
      game.declare_draw!(1)
      expect(game.reload.over?).to be(true)
      phone = fresh_phone
      phone.get "/"

      expect(hrefs(phone)).to eq([ "/games/#{game.public_id}" ])
      expect(card_text(phone)).to include(game.phases.order(:number).last.title)
    end

    it "lists two claimed games, newest game first, each with its own link (AC-1.5)" do
      older, = claimed_game
      newer, = claimed_game
      older.update_columns(created_at: 2.days.ago)
      newer.update_columns(created_at: 1.day.ago)
      phone = fresh_phone
      phone.get "/"

      expect(hrefs(phone)).to eq([ "/games/#{newer.public_id}", "/games/#{older.public_id}" ])
    end

    it "drops a claimed game that has no phase, and still draws the page (AC-1.6)" do
      broken, = claimed_game
      kept, = claimed_game
      broken.phases.delete_all
      phone = fresh_phone
      phone.get "/"

      expect(phone.response).to have_http_status(:ok)
      expect(hrefs(phone)).to eq([ "/games/#{kept.public_id}" ])
    end
  end

  describe "one card per game (Story 2)" do
    it "shows a hosted game whose host seat the account claimed once, with the seat's power, on the seat page (AC-2.1)" do
      mine = Game.start!(host: ann, power: "germany").game
      mine.host_seat.claim_by(ann)
      phone = fresh_phone
      phone.get "/"

      expect(hrefs(phone)).to eq([ "/games/#{mine.public_id}" ])
      expect(card_text(phone)).to include("You host this game").and include("Germany")
    end

    it "shows a hosted game whose other seat the account claimed once, without a power, on the host page (AC-2.1)" do
      mine = Game.start!(host: ann, power: "germany").game
      mine.take_seat!("italy").first.claim_by(ann)
      phone = fresh_phone
      phone.get "/"

      expect(hrefs(phone)).to eq([ "/games/#{mine.public_id}/host" ])
      expect(card_text(phone)).to include("You host this game")
      expect(card_text(phone)).not_to include("Italy")
    end

    it "shows the cookie's seat when a valid cookie and the account name different seats of one game (AC-2.2)" do
      game, = claimed_game(power: "italy")
      france, france_token = game.take_seat!("france")
      expect(france.account_id).to be_nil
      phone = fresh_phone
      phone.get "/games/#{game.public_id}/seat-link", params: { token: france_token }
      phone.get "/"

      expect(hrefs(phone)).to eq([ "/games/#{game.public_id}" ])
      expect(card_text(phone)).to include("France")
      expect(card_text(phone)).not_to include("Italy")
    end

    it "keeps a game a valid host cookie makes claimable under Claim your games only, and lists it by the claim elsewhere (AC-2.3)" do
      legacy = legacy_game
      id = legacy.game.public_id
      legacy.game.take_seat!("france").first.claim_by(ann)

      cookie_phone = legacy_cookie_session(legacy)
      sign_in_session(ann, session: cookie_phone)
      cookie_phone.get "/"
      expect(section_hrefs(cookie_phone, "Claim your games")).to eq([ "/games/#{id}/host-link" ])
      expect(section_hrefs(cookie_phone, "Your games")).to be_empty

      other = fresh_phone
      other.get "/"
      expect(section_hrefs(other, "Your games")).to eq([ "/games/#{id}" ])
      expect(section_hrefs(other, "Claim your games")).to be_empty
    end

    it "puts claimed and hosted games in one list, newest game first (AC-2.4)" do
      hosted = Game.start!(host: ann, power: "england").game
      claimed, = claimed_game
      hosted.update_columns(created_at: 2.days.ago)
      claimed.update_columns(created_at: 1.day.ago)
      phone = fresh_phone
      phone.get "/"

      expect(hrefs(phone)).to eq([ "/games/#{claimed.public_id}", "/games/#{hosted.public_id}/host" ])
    end
  end

  describe "a seat that ended no longer lists its game (Story 3)" do
    it "drops a game the account released (AC-3.1)" do
      game, = claimed_game
      mine = fresh_phone
      mine.get "/"
      expect(hrefs(mine)).to eq([ "/games/#{game.public_id}" ])

      mine.delete "/account/seats/#{game.public_id}"
      fresh = fresh_phone
      fresh.get "/"

      expect(hrefs(fresh)).to be_empty
    end

    it "drops a game whose seat the host reissued (AC-3.2)" do
      game, seat = claimed_game
      mine = fresh_phone
      mine.get "/"
      expect(hrefs(mine)).to eq([ "/games/#{game.public_id}" ])

      game.reissue_seat!(seat)
      fresh = fresh_phone
      fresh.get "/"

      expect(hrefs(fresh)).to be_empty
    end

    it "still lists a released seat's game when the browser holds a valid seat cookie of it (AC-3.3)" do
      game = Game.start!(host: make_account(email: unique_email), power: "england").game
      seat, token = game.take_seat!("france")
      seat.claim_by(ann)
      phone = fresh_phone
      phone.get "/games/#{game.public_id}/seat-link", params: { token: token }
      phone.delete "/account/seats/#{game.public_id}"
      phone.get "/"

      expect(hrefs(phone)).to eq([ "/games/#{game.public_id}" ])
      expect(card_text(phone)).to include("France")
    end
  end

  describe "queries and limits (Story 4)" do
    it "makes five statements on games, seats and phases for an account that hosts and holds claims, however many (AC-4.1)" do
      Game.start!(host: ann, power: "england")
      claimed_game
      phone = fresh_phone
      one = game_queries(phone)
      expect(one.size).to eq(5), one.join("\n")

      4.times do
        Game.start!(host: ann, power: "france")
        claimed_game
      end
      many = game_queries(phone)

      expect(many.size).to eq(5), many.join("\n")
      expect(hrefs(phone).size).to eq(10)
    end

    it "makes no statement for a signed-out request with no cookies (AC-4.1)" do
      claimed_game
      expect(game_queries(open_session)).to be_empty
    end

    it "lists the 40 newest claimed games and no more, and each source gives its own 40 (AC-4.2)" do
      games = Array.new(41) { |i| claimed_game.first.tap { |game| game.update_columns(created_at: Time.utc(2026, 1, 1) + i.hours) } }
      phone = fresh_phone
      phone.get "/"
      expect(hrefs(phone)).to eq(games.last(40).reverse.map { |game| "/games/#{game.public_id}" })

      hosted = Array.new(40) { |i| Game.start!(host: ann, power: "england").game.tap { |game| game.update_columns(created_at: Time.utc(2026, 2, 1) + i.hours) } }
      phone.get "/"
      expect(hrefs(phone).size).to eq(80)
      expect(hrefs(phone).first).to eq("/games/#{hosted.last.public_id}/host")
    end
  end

  describe "order secrecy (Story 5)" do
    it "shows no order, no submission state, and nothing of the other seats (AC-5.1)" do
      game, = claimed_game
      bob.update!(name: "Bobby")
      game.host_seat.claim_by(bob) # England comes before ann's France, so a wrong seat choice shows
      italy, = game.take_seat!("italy")
      italy.save_orders!(game.current_phase, { "ven" => json_of(rules_order(:hold, :italy, :ven)) })
      phone = fresh_phone
      phone.get "/"
      expect(hrefs(phone)).to eq([ "/games/#{game.public_id}" ])

      text = page(phone).at_css("main").text
      expect(text).to include("France")
      expect(text).not_to include("bob@example.org")
      expect(text).not_to include("Bobby")
      expect(text).not_to include("England")
      expect(text).not_to include("Italy")
      expect(text).not_to match(/\bven\b|Venice|Submitted/i)
    end
  end
end
