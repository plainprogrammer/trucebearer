require "rails_helper"

# A retired game leaves "Your games" and is listed only to its host, on the account page (docs/behavior/games-and-joining.md, "The home page").
RSpec.describe "The lists and a retired game", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  around { |example| with_passphrase { example.run } }

  let(:account) { make_account(email: unique_email) }
  let(:phone) { sign_in_session(account).first }

  def page(session) = Nokogiri::HTML5(session.response.body)

  def cards(session)
    session.get "/"
    page(session).css("a.game-card").map { |a| a["href"] }
  end

  def empty_sentence(session)
    session.get "/"
    page(session).at_css(".empty-state")&.text
  end

  def hosted(host = account, name: nil) = Game.start!(host: host, power: "england", name: name).game

  def claimed_by(holder, game) = game.take_seat!("france").first.tap { |seat| seat.claim_by(holder) }

  def retired_section(session)
    session.get "/account"
    page(session).at_css("[data-retired-games]")
  end

  describe "the home page" do
    it "spends one of the forty examined cookie ids on a retired game's cookie, as on any dead one" do
      seated = lambda do
        game = hosted
        token = game.take_seat!("france").last
        browser = open_session.tap { |session| session.get "/games/#{game.public_id}/seat-link", params: { token: token } }
        [ game, "seat_#{game.public_id}=#{Rack::Utils.escape(browser.cookies["seat_#{game.public_id}"])}" ]
      end
      retired, dead = seated.call
      live, mine = seated.call
      retired.retire!
      filler = Array.new(39) { |i| "seat_#{format('%012d', i)}=junk" }
      listed = lambda do |pairs|
        session = open_session
        session.get "/", headers: { "HTTP_COOKIE" => pairs.join("; ") }
        page(session).css("a.game-card").map { |a| a["href"] }
      end

      expect(listed.call([ dead, *filler, mine ])).to be_empty # mine is the 41st
      expect(listed.call([ dead, *filler.drop(1), mine ])).to eq([ "/games/#{live.public_id}" ]) # the 40th
    end

    it "has no card for a retired game by a cookie, a claimed seat or the host" do
      created = create_game(power: "england")
      game = created.game
      guest = open_session.tap { |session| session.get "/games/#{game.public_id}/seat-link", params: { token: game.take_seat!("italy").last } }
      claimed_by(account, game)
      viewers = { "a seat cookie" => guest, "a claimed seat" => phone, "the host" => created.session }

      viewers.each { |name, session| expect(cards(session).size).to eq(1), name }
      game.retire!

      viewers.each { |name, session| expect(cards(session)).to be_empty, name }
    end

    it "is never restored from the cache" do
      phone.get "/"

      expect(page(phone).at_css("meta[name=turbo-cache-control][content=no-cache]")).to be_present
    end

    it "gives none of the account's forty places to newer retired games, hosted or claimed" do
      mine = hosted
      theirs = hosted(make_account(email: unique_email))
      claimed_by(account, theirs)
      travel(1.hour) do
        40.times do
          hosted.retire!
          hosted(make_account(email: unique_email)).tap { |game| claimed_by(account, game) }.retire!
        end
      end

      expect(cards(phone)).to contain_exactly("/games/#{mine.public_id}/host", "/games/#{theirs.public_id}")
    end

    it "says there are no games in play when only retired ones are left, hosted or claimed" do
      hosted.retire!
      expect(empty_sentence(phone)).to eq("You have no games in play. Create one, or join one with a code.")

      holder = make_account(email: unique_email)
      game = hosted(make_account(email: unique_email))
      claimed_by(holder, game)
      game.retire!
      expect(empty_sentence(sign_in_session(holder).first)).to eq("You have no games in play. Create one, or join one with a code.")
    end

    it "reads as before for an account with no game at all, and draws no sentence beside a card" do
      expect(empty_sentence(phone)).to eq("You have no games yet. Create one, or join one with a code.")

      hosted.retire!
      hosted
      expect(empty_sentence(phone)).to be_nil
    end
  end

  it "still opens a retired game's seat by cookie, seat link and claimed seat" do
    game = hosted(make_account(email: unique_email))
    token = game.take_seat!("italy").last
    guest = open_session.tap { |session| session.get "/games/#{game.public_id}/seat-link", params: { token: token } }
    claimed_by(account, game)
    game.retire!

    [ guest, phone ].each do |session|
      session.get "/games/#{game.public_id}"
      expect(session.response).to have_http_status(:ok)
    end
    late = open_session
    late.get "/games/#{game.public_id}/seat-link", params: { token: token }
    late.follow_redirect!
    expect(late.response).to have_http_status(:ok)
  end

  describe "the account page" do
    it "lists the host's retired games, most recently retired first, each with its date and a way to its host page" do
      named = hosted(name: "Friday night")
      unnamed = travel_to(Time.utc(2026, 11, 2, 12)) { hosted }
      travel_to(Time.utc(2027, 1, 4, 12)) { named.retire! }
      travel_to(Time.utc(2027, 1, 5, 12)) { unnamed.retire! }
      hosted

      section = retired_section(phone)

      expect(section.at_css("h2").text).to eq("Retired games")
      expect(section.css("[data-retired-game]").map { |row| row.at_css("p").text.squish }).to eq([ "Started 2 Nov 2026. Retired 5 Jan 2027.", "Friday night. Retired 4 Jan 2027." ])
      expect(section.css("a").map { |a| [ a.text.strip, a["href"], a["aria-label"] ] }).to eq([
        [ "Open", "/games/#{unnamed.public_id}/host", "Open Started 2 Nov 2026" ],
        [ "Open", "/games/#{named.public_id}/host", "Open Friday night" ]
      ])
    end

    it "draws no section with no retired game, and never shows another account's" do
      hosted
      expect(retired_section(phone)).to be_nil

      theirs = hosted(make_account(email: unique_email))
      claimed_by(account, theirs)
      theirs.retire!

      expect(retired_section(phone)).to be_nil
      expect(page(phone).css("[data-seat]").map { |row| row["data-seat"] }).to eq([ theirs.public_id ])
    end

    it "lists at most forty, in a number of queries that does not grow with them" do
      count = lambda do
        queries = []
        counter = ->(*, payload) { queries << payload[:sql] if payload[:name] != "SCHEMA" && payload[:sql].match?(/FROM "(?:games|seats|phases)"/) }
        ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { phone.get "/account" }
        queries.size
      end
      hosted.retire!
      one = count.call
      41.times { hosted.retire! }

      expect(count.call).to eq(one)
      expect(retired_section(phone).css("[data-retired-game]").size).to eq(40)
    end
  end
end
