require "rails_helper"

# Spec 043 D6: the home page lists the games the signed-in account hosts with the guest games the browser holds, lists the games a
# legacy host cookie could claim apart from them, and says so when a signed-in browser has nothing.
RSpec.describe "Your games", type: :request do
  def page(phone) = Nokogiri::HTML5(phone.response.body)
  def hrefs(phone) = page(phone).css("a.game-card").map { |card| card["href"] }
  def card_text(phone, index = 0) = page(phone).css("a.game-card")[index].text.squish

  # The hrefs and words of the cards under one heading ("Your games" or "Claim your games"), in order.
  def section_hrefs(phone, heading)
    section = page(phone).css("section").find { |node| node.at_css("h2")&.text == heading }
    section ? section.css("a.game-card").map { |card| card["href"] } : []
  end

  def seat_phone(started, session: open_session)
    session.tap { |phone| phone.get "/games/#{started.game.public_id}/seat-link", params: { token: started.seat_token } }
  end

  it "lists the games the account hosts on a browser with no cookie, newest first, and shows no empty state" do
    ann = make_account
    older = Game.start!(host: ann, power: "england").game
    newer = Game.start!(host: ann, power: "france").game
    phone, = sign_in_session(ann)
    phone.get "/"
    page = Nokogiri::HTML5(phone.response.body)
    expect(page.css("a.game-card").map { |a| a["href"] }).to eq([ "/games/#{newer.public_id}/host", "/games/#{older.public_id}/host" ])
    expect(page.text).to include("You host this game")
    expect(page.at_css(".empty-state")).to be_nil
  end

  it "draws .empty-state in place of the list for a signed-in browser with nothing, and keeps both buttons" do # AC-6.4
    phone, = sign_in_session(make_account)
    phone.get "/"

    body = page(phone)
    expect(body.css(".empty-state").size).to eq(1)
    expect(body.at_css(".empty-state").name).to eq("p")
    expect(body.at_css(".empty-state").text).to eq("You have no games yet. Create one, or join one with a code.")
    expect(body.css("h2").map(&:text)).not_to include("Your games", "Claim your games")
    expect(body.css("a.game-card")).to be_empty
    expect(body.at_css("main a.button[href='/games/new']").text).to eq("Create a game")
    expect(body.at_css("main a.button.button--secondary[href='/join']").text).to eq("Join a game")
    expect(body.at_css(".empty-state").text).not_to match(/England|France|Germany|Started/)
  end

  it "has no .empty-state and shows Sign in to host a game when signed out, with Join a game and the lost-seat note" do # AC-6.5
    get "/"

    body = Nokogiri::HTML5(response.body)
    expect(body.at_css(".empty-state")).to be_nil
    expect(body.at_css("main a.button[href='/sign-in']").text).to eq("Sign in to host a game")
    expect(body.at_css("main a.button[href='/games/new']")).to be_nil
    expect(body.css("main a.button").map(&:text)).to eq([ "Sign in to host a game", "Join a game" ])
    expect(body.at_css("main a.button.button--secondary[href='/join']").text).to eq("Join a game")
    expect(body.text).to include("Lost your seat? Ask the host for a new QR code.")
  end

  it "keeps the seat cards of a signed-in browser, without the host line" do # AC-6.3
    other = Game.start!(host: make_account(email: unique_email), power: "england")
    phone, = sign_in_session(make_account)
    seat_phone(other, session: phone)
    phone.get "/"

    expect(hrefs(phone)).to eq([ "/games/#{other.game.public_id}" ])
    expect(card_text(phone)).to include("England")
    expect(card_text(phone)).not_to include("You host this game")
    expect(page(phone).at_css(".empty-state")).to be_nil
  end

  describe "a legacy host cookie (AC-6.6)" do
    let(:legacy) { legacy_game }
    let(:id) { legacy.game.public_id }

    it "is listed under Claim your games, signed in or not, and not under Your games" do
      signed_out = legacy_cookie_session(legacy)
      signed_in = legacy_cookie_session(legacy)
      sign_in_session(make_account, session: signed_in)
      [ signed_out, signed_in ].each do |phone|
        phone.get "/"

        expect(section_hrefs(phone, "Claim your games")).to eq([ "/games/#{id}/host-link" ])
        expect(section_hrefs(phone, "Your games")).to be_empty
        expect(page(phone).css("h2").map(&:text)).not_to include("Your games")
        expect(card_text(phone)).to include("Claim it to keep hosting it.")
        expect(card_text(phone)).not_to include("You host this game")
        expect(page(phone).at_css(".empty-state")).to be_nil
      end
    end

    it "is listed once, under Claim your games, when the browser holds both its host_ and its seat_ cookie, and under Your games after the claim" do
      ann = make_account
      phone = legacy_cookie_session(legacy)
      sign_in_session(ann, session: phone)
      phone.get "/games/#{id}/seat-link", params: { token: legacy.seat_token }
      phone.get "/"

      expect(hrefs(phone)).to eq([ "/games/#{id}/host-link" ])
      expect(section_hrefs(phone, "Claim your games")).to eq([ "/games/#{id}/host-link" ])

      phone.post "/games/#{id}/host-link"
      phone.get "/"

      expect(section_hrefs(phone, "Claim your games")).to be_empty
      expect(section_hrefs(phone, "Your games").size).to eq(1)
      expect(hrefs(phone).size).to eq(1)
      expect(card_text(phone)).to include("You host this game")

      other = open_session
      sign_in_session(make_account(email: unique_email), session: other)
      other.get "/"
      expect(hrefs(other)).to be_empty
      expect(page(other).at_css(".empty-state")).to be_present
    end
  end

  it "makes one card of a hosted game that also has a seat cookie" do # AC-6.2
    started = Game.start!(host: host_account, power: "england")
    id = started.game.public_id
    phone = seat_phone(started) # the seat cookie first: a signed-in host's seat link stores nothing (spec 026 D5)
    sign_in_session(host_account, session: phone)
    phone.get "/"

    expect(hrefs(phone)).to eq([ "/games/#{id}" ]) # the host's own seat page, as spec 028 D5 has it
    expect(card_text(phone)).to include("England").and include("You host this game")

    other = open_session # the same game as a host with no cookie: one card, to the host page
    sign_in_session(host_account, session: other)
    other.get "/"
    expect(hrefs(other)).to eq([ "/games/#{id}/host" ])
  end

  it "lists neither a junk, tampered or foreign cookie's game nor another account's games" do # AC-6.7
    mine = Game.start!(host: host_account, power: "england")
    theirs = Game.start!(host: make_account(email: unique_email), power: "france")
    id = theirs.game.public_id
    tampered = signed_cookie_value("seat_#{id}", theirs.seat_token).sub(/.\z/) { |ch| ch == "a" ? "b" : "a" }
    foreign = signed_cookie_value("seat_#{id}", mine.seat_token)
    cookies = { "seat_#{id}" => "junk", "host_#{id}" => "junk" }
    [ cookies, { "seat_#{id}" => tampered }, { "seat_#{id}" => foreign } ].each do |set|
      phone, = sign_in_session(make_account(email: unique_email))
      set.each { |name, value| phone.cookies[name] = value }
      phone.get "/"

      expect(hrefs(phone)).to be_empty, set.inspect
      expect(phone.response.body).not_to include(id)
      expect(phone.response.body).not_to include(mine.game.public_id)
    end
  end

  it "sends no-store, and lists the same guest games to a signed-in and a signed-out browser with the same cookies" do # AC-6.9
    one = Game.start!(host: make_account(email: unique_email), power: "england")
    two = Game.start!(host: make_account(email: unique_email), power: "france")
    signed_out = open_session
    signed_in, = sign_in_session(make_account)
    [ signed_out, signed_in ].each { |phone| [ one, two ].each { |started| seat_phone(started, session: phone) } }
    [ signed_out, signed_in ].each { |phone| phone.get "/" }

    expect(signed_out.response.headers["Cache-Control"]).to include("no-store")
    expect(signed_in.response.headers["Cache-Control"]).to include("no-store")
    expect(hrefs(signed_in)).to eq(hrefs(signed_out))
    expect(hrefs(signed_in).size).to eq(2)
  end

  it "caps the account's games at the 40 newest" do # AC-6.1
    ann = make_account
    games = Array.new(41) { |i| Game.start!(host: ann, power: "england").game.tap { |game| game.update_columns(created_at: Time.utc(2026, 1, 1) + i.hours) } }
    phone, = sign_in_session(ann)
    phone.get "/"

    expect(hrefs(phone)).to eq(games.last(40).reverse.map { |game| "/games/#{game.public_id}/host" })
  end

  it "reads the games of an account in a number of queries that does not grow with the games" do # spec 043 D6, spec 028 D3
    ann = make_account
    count = lambda do |phone|
      queries = []
      counter = ->(*, payload) { queries << payload[:sql] if payload[:name] != "SCHEMA" && payload[:sql].match?(/FROM "(?:games|seats|phases)"/) }
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { phone.get "/" }
      queries.size
    end
    Game.start!(host: ann, power: "england")
    phone, = sign_in_session(ann)
    one = count.call(phone)
    4.times { Game.start!(host: ann, power: "france") }

    expect(count.call(phone)).to eq(one)
    expect(hrefs(phone).size).to eq(5)
  end
end
