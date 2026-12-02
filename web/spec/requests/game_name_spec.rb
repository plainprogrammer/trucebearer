require "rails_helper"

# An optional name for a game, from the create form to the host page (docs/behavior/games-and-joining.md, "The game name").
RSpec.describe "Naming a game", type: :request do
  # The passphrase variable is set, so the form has the field and the wrong-passphrase examples apply (spec 043 D2).
  around { |example| with_passphrase { example.run } }

  # Creating a game needs an account (spec 043 D2): a fresh account signed in on a fresh phone.
  def signed_in_phone = sign_in_session(make_account(email: unique_email)).first

  def post_game(name:, power: "england", passphrase: GameFlow::PASSPHRASE, session: signed_in_phone)
    session.post "/games", params: { passphrase: passphrase, power: power, name: name }
    session
  end

  it "stores the name and shows it on the host page (AC-1.1)" do
    session = post_game(name: "Friday group")
    expect(Game.count).to eq(1)
    expect(Game.last.name).to eq("Friday group")

    session.follow_redirect!
    expect(session.response).to have_http_status(:ok)
    expect(Nokogiri::HTML5(session.response.body).at_css("main p[data-game-name] strong").text).to eq("Friday group")
  end

  def page(session) = Nokogiri::HTML5(session.response.body)

  def field(session) = page(session).at_css("input[name=name]")

  def refused(name:, **rest)
    expect { post_game(name: name, **rest) }.not_to change { [ Game.count, Seat.count ] }
  end

  describe "the form (AC-1.2)" do
    let(:phone) { signed_in_phone }

    before { phone.get "/games/new" }

    it "has one optional name field with its label, limit and hint, between the passphrase and the power tiles" do
      doc = Nokogiri::HTML5(phone.response.body)
      input = doc.css("input[name=name]")

      expect(input.size).to eq(1)
      expect(input.first["type"]).to eq("text")
      expect(input.first["maxlength"]).to eq("40")
      expect(input.first["autocomplete"]).to eq("off")
      expect(input.first["value"]).to be_nil
      expect(input.first["class"]).to include("control")
      label = doc.at_css("label[for=#{input.first['id']}]")
      expect(label.text.squish).to eq("Game name (optional)")
      hint = doc.at_css("##{input.first['aria-describedby']}")
      expect(hint.text).to include("optional").and include("40")
      order = doc.css("input[name=passphrase], input[name=name], button.power-tile").map { |node| node["name"] == "passphrase" ? :passphrase : (node["name"] == "name" ? :name : :tile) }
      expect(order).to eq([ :passphrase, :name ] + [ :tile ] * 7)
    end
  end

  describe "a blank name is none (AC-1.3)" do
    { "none" => nil, "empty" => "", "spaces" => "   ", "a tab" => "\t", "a newline" => "\n", "a no-break space" => "\u00A0",
      "a zero-width space" => "\u200B", "joiners only" => "\u200D\u200D", "a combining mark" => "\u0301", "a hangul filler" => "\u3164" }.each do |label, name|
      it "stores no name for #{label}" do
        post_game(name: name)

        expect(Game.count).to eq(1)
        expect(Game.last.name).to be_nil
      end
    end
  end

  describe "the name is cleaned (AC-1.4)" do
    {
      "whitespace of every kind" => [ "  Friday\t\nnight   group\u00A0 ", "Friday night group" ],
      "a NUL between letters" => [ "Fri\u0000day", "Friday" ],
      "an escape between letters" => [ "Fri\u001Bday", "Friday" ],
      "a right-to-left override" => [ "Fri\u202Eday", "Friday" ],
      "an isolate" => [ "Fri\u2066day", "Friday" ],
      "a left-to-right mark" => [ "Fri\u200Eday", "Friday" ],
      "a zero-width space between letters" => [ "Fri\u200Bday", "Friday" ],
      "a zero-width space between words" => [ "Friday \u200B group", "Friday group" ],
      "a joined emoji" => [ "\u{1F468}\u200D\u{1F469}\u200D\u{1F467}", "\u{1F468}\u200D\u{1F469}\u200D\u{1F467}" ]
    }.each do |label, (typed, stored)|
      it "stores #{stored.inspect} for #{label}" do
        post_game(name: typed)

        expect(Game.last.name).to eq(stored)
      end
    end
  end

  describe "the limit (AC-1.5, AC-1.6, AC-1.7)" do
    it "accepts exactly 40 characters" do
      post_game(name: "x" * 40)

      expect(Game.last.name).to eq("x" * 40)
    end

    it "refuses 41 with one message, no game, no cookie, and the first 40 characters back in the field" do
      session = signed_in_phone
      refused(name: "x" * 40 + "y", session: session)

      expect(session.response).to have_http_status(:unprocessable_content)
      expect(session.response.body).to include("Keep the name to 40 characters or fewer.")
      expect(cookie_lines(session.response).grep(/\A(?:host|seat)_/)).to be_empty
      expect(field(session)["value"]).to eq("x" * 40)
    end

    it "counts characters, not bytes: 40 accented letters pass and 41 do not" do
      post_game(name: "\u00E9" * 40)
      expect(Game.last.name).to eq("\u00E9" * 40)

      Rails.cache.clear
      refused(name: "\u00E9" * 41)
    end

    it "counts an emoji as one character: 40 pass and 41 do not" do
      post_game(name: "\u{1F600}" * 40)
      expect(Game.last.name).to eq("\u{1F600}" * 40)

      Rails.cache.clear
      refused(name: "\u{1F600}" * 41)
    end

    it "counts the cleaned name: 41 characters with padding that cleaning removes are accepted" do
      post_game(name: " x" + "x" * 38 + "  ")
      expect(Game.last.name).to eq("x" * 39)

      Rails.cache.clear
      post_game(name: "x" * 40 + " ")
      expect(Game.count).to eq(2)
    end
  end

  describe "the order of the refusals (AC-1.8)" do
    it "shows the passphrase message and keeps the valid name in the field" do
      session = signed_in_phone
      refused(name: "Friday group", passphrase: "wrong", session: session)

      expect(session.response).to have_http_status(:unprocessable_content)
      expect(session.response.body).to include("That passphrase isn&#39;t right.")
      expect(field(session)["value"]).to eq("Friday group")
    end

    it "shows the passphrase message and no name message for a wrong passphrase and a long name" do
      session = signed_in_phone
      refused(name: "x" * 41, passphrase: "wrong", session: session)

      expect(session.response.body).to include("That passphrase isn&#39;t right.")
      expect(session.response.body).not_to include("Keep the name")
    end

    it "shows the power message and keeps the valid name in the field" do
      session = signed_in_phone
      refused(name: "Friday group", power: "", session: session)

      expect(session.response.body).to include("Pick one of the seven powers.")
      expect(field(session)["value"]).to eq("Friday group")
    end

    it "shows the power message, not the name message, for no power and a long name" do
      session = signed_in_phone
      refused(name: "x" * 41, power: "", session: session)

      expect(session.response.body).to include("Pick one of the seven powers.")
      expect(session.response.body).not_to include("Keep the name")
    end

    it "still answers every kind of wrong passphrase alike when the same name is posted each time" do
      without_token = ->(body) { body.gsub(/(authenticity_token|csrf-token)[^>]*>/, "") }
      session = signed_in_phone
      post_game(name: "Friday group", passphrase: "wrong", session: session)
      reference = without_token.call(session.response.body)

      [ "", nil, "open sesam", "open sesamee", "Open sesame" ].each do |guess|
        post_game(name: "Friday group", passphrase: guess, session: session)

        expect(session.response).to have_http_status(:unprocessable_content)
        expect(without_token.call(session.response.body)).to eq(reference)
      end
      expect(Game.count).to eq(0)
    end
  end

  describe "a huge name (AC-1.9)" do
    it "is refused without being echoed back" do
      session = signed_in_phone
      refused(name: "x" * 100_000, session: session)

      expect(session.response).to have_http_status(:unprocessable_content)
      expect(session.response.body).to include("Keep the name to 40 characters or fewer.")
      expect(field(session)["value"]).to eq("x" * 40)
      expect(session.response.body.bytesize).to be < 50_000
    end
  end

  describe "a name that is not text (AC-1.10)" do
    it "is no name when it arrives as an array" do
      signed_in_phone.post "/games", params: { passphrase: GameFlow::PASSPHRASE, power: "england", name: [ "Friday group" ] }

      expect(Game.count).to eq(1)
      expect(Game.last.name).to be_nil
    end

    it "is no name when it arrives as a hash" do
      signed_in_phone.post "/games", params: { passphrase: GameFlow::PASSPHRASE, power: "england", name: { "a" => "Friday group" } }

      expect(Game.count).to eq(1)
      expect(Game.last.name).to be_nil
    end
  end

  describe "a game made before names (AC-1.11)" do
    it "has no name and its host page shows its date and no error" do
      created = create_game
      created.game.update_columns(name: nil)
      created.session.get "/games/#{created.game.public_id}/host"

      expect(created.session.response).to have_http_status(:ok)
      doc = Nokogiri::HTML5(created.session.response.body)
      expect(doc.at_css("main p[data-game-started]").text).to include("Started")
    end
  end

  # A phone that holds the seat of a game that Game.start! made (:seat) and is signed in as its host account (:host), as the home page's
  # request specs build them.
  def phone_for(started, *kinds)
    open_session.tap do |session|
      kinds.each do |kind|
        if kind == :host
          sign_in_session(started.game.host_account, session: session)
        else
          session.get "/games/#{started.game.public_id}/seat-link", params: { token: started.seat_token }
        end
      end
    end
  end

  def cards(phone) = Nokogiri::HTML5(phone.response.body).css("main a.game-card")

  describe "the game card (AC-2.1, AC-2.2, AC-2.3, AC-2.5)" do
    it "shows the name as the title and the date as the note for a named game" do
      started = Game.start!(host: host_account, power: "england", name: "Friday group")
      phone = phone_for(started, :seat)
      phone.get "/"

      card = cards(phone).first
      expect(card.at_css(".game-card__title").text.squish).to eq("Friday group")
      notes = card.css(".game-card__note").map { |note| note.text.squish }
      expect(notes).to eq([ "Started #{started.game.created_at.utc.strftime('%-d %b %Y')}" ])
      expect(card.at_css(".game-card__note time")["datetime"]).to eq(started.game.created_at.utc.iso8601)
      expect(card["href"]).to eq("/games/#{started.game.public_id}")
      expect(card.at_css(".phase-header__title").text).to eq(started.game.current_phase.title)
      expect(card.text).to include("England")
    end

    it "shows the date as the title and no second date for a game with no name" do
      started = Game.start!(host: host_account, power: "england")
      phone = phone_for(started, :seat)
      phone.get "/"

      card = cards(phone).first
      expect(card.at_css(".game-card__title").text.squish).to eq("Started #{started.game.created_at.utc.strftime('%-d %b %Y')}")
      expect(card.css(".game-card__note")).to be_empty
      expect(card.css("time").size).to eq(1)
    end

    it "puts the date line before the words a host sees" do
      started = Game.start!(host: host_account, power: "germany", name: "Friday group")
      phone = phone_for(started, :seat, :host)
      phone.get "/"

      notes = cards(phone).first.css(".game-card__note").map { |note| note.text.squish }
      expect(notes).to eq([ "Started #{started.game.created_at.utc.strftime('%-d %b %Y')}", "You host this game" ])
    end

    it "tells two games with one name apart by the date line" do
      older = Game.start!(host: host_account, power: "england", name: "Friday group")
      newer = Game.start!(host: host_account, power: "england", name: "Friday group")
      older.game.update_columns(created_at: Time.utc(2026, 3, 3, 12))
      newer.game.update_columns(created_at: Time.utc(2026, 4, 4, 12))
      phone = open_session
      [ older, newer ].each { |started| phone.get "/games/#{started.game.public_id}/seat-link", params: { token: started.seat_token } }
      phone.get "/"

      expect(cards(phone).map { |card| card.at_css(".game-card__title").text.squish }).to eq([ "Friday group", "Friday group" ])
      expect(cards(phone).map { |card| card.at_css(".game-card__note").text.squish }).to eq([ "Started 4 Apr 2026", "Started 3 Mar 2026" ])
    end

    it "is plain text: the card is its only link and holds no break and no element but its own" do
      started = Game.start!(host: host_account, power: "england", name: "Friday group")
      phone = phone_for(started, :seat)
      phone.get "/"

      card = cards(phone).first
      expect(card.css("a")).to be_empty
      expect(card.at_css(".game-card__title").elements).to be_empty
      expect(card.css("br")).to be_empty
    end

    it "keeps the home page no-store" do
      phone = phone_for(Game.start!(host: host_account, power: "england", name: "Friday group"), :seat)
      phone.get "/"

      expect(phone.response.headers["Cache-Control"]).to include("no-store")
    end
  end

  describe "the host page (AC-2.4, AC-2.6, AC-2.7)" do
    def host_page(name)
      created = create_game(name: name)
      created.session.get "/games/#{created.game.public_id}/host"
      created.session
    end

    it "shows a named game's name in bold and then the date, under an h1 that is still Your game" do
      session = host_page("Friday group")
      doc = page(session)

      expect(doc.at_css("main h1").text).to eq("Your game")
      expect(doc.at_css("title").text).not_to include("Friday group")
      name = doc.at_css("main p[data-game-name]")
      expect(name.elements.map(&:name)).to eq([ "strong" ])
      expect(name.text).to eq("Friday group")
      started = doc.at_css("main p.text-muted[data-game-started]")
      expect(started.text.squish).to start_with("Started ")
      expect(started.elements.map(&:name)).to eq([ "time" ])
      expect(name.css("a, br")).to be_empty
      expect(started.css("a, br")).to be_empty
      expect(doc.css("main p[data-game-name]").first.next_element).to eq(started)
    end

    it "shows the date alone for a game with no name" do
      doc = page(host_page(nil))

      expect(doc.css("main p[data-game-name]")).to be_empty
      expect(doc.css("main p[data-game-started]").size).to eq(1)
    end

    it "stays no-store" do
      expect(host_page("Friday group").response.headers["Cache-Control"]).to include("no-store")
    end
  end

  describe "the name is a name and nothing else (AC-3.1 to AC-3.5)" do
    hostile = [
      "<script>alert(1)</script>",
      %("><img src=x onerror=alert(1)>),
      "&amp;",
      "<b>bold</b>",
      "'; DROP TABLE games; --"
    ]

    hostile.each do |name|
      it "draws #{name.inspect} as the characters typed, on the card and the host page" do
        created = create_game(name: name)
        stored = created.game.name
        created.session.get "/"
        card = Nokogiri::HTML5(created.session.response.body).at_css("main a.game-card .game-card__title")

        expect(card.text).to eq(stored)
        expect(card.elements).to be_empty
        main = Nokogiri::HTML5(created.session.response.body).at_css("main")
        expect(main.css("script, img, b")).to be_empty

        created.session.get "/games/#{created.game.public_id}/host"
        host = Nokogiri::HTML5(created.session.response.body).at_css("main")
        expect(host.at_css("p[data-game-name] strong").text).to eq(stored)
        expect(host.css("script, img, b")).to be_empty
        expect(Game.count).to eq(1) # the games table is intact
      end
    end

    it "escapes the markup in the raw body (AC-3.1)" do
      created = create_game(name: "<script>alert(1)</script>")
      created.session.get "/games/#{created.game.public_id}/host"

      expect(created.session.response.body).to include("&lt;script&gt;alert(1)&lt;/script&gt;")
      expect(created.session.response.body).not_to include("<script>alert(1)")
    end

    it "shows an ampersand entity as five typed characters (AC-3.2)" do
      created = create_game(name: "&amp;")
      created.session.get "/games/#{created.game.public_id}/host"

      expect(page(created.session).at_css("main p[data-game-name]").text).to eq("&amp;")
      expect(created.session.response.body).to include("&amp;amp;")
    end

    it "puts a hostile name in the refused form's value attribute, escaped, with no second input (AC-3.3)" do
      session = signed_in_phone
      typed = %("><input autofocus onfocus=alert(1)>)
      refused(name: typed, power: "", session: session)

      doc = page(session)
      expect(doc.css("input[name=name]").size).to eq(1)
      expect(doc.at_css("input[name=name]")["value"]).to eq(typed)
      expect(session.response.body).to include("&quot;&gt;&lt;input autofocus")
      expect(doc.css("input[autofocus], input[onfocus]")).to be_empty
    end

    it "draws quotes and apostrophes as typed (AC-3.5)" do
      [ "Friday group", "Dad's table", %(Tuesday "board" night) ].each do |name|
        Rails.cache.clear
        created = create_game(name: name)
        created.session.get "/games/#{created.game.public_id}/host"

        expect(page(created.session).at_css("main p[data-game-name]").text).to eq(name)
      end
    end

    it "draws no bidirectional control (AC-3.4)" do
      created = create_game(name: "Fri\u202Eday\u2066")
      created.session.get "/"

      expect(Nokogiri::HTML5(created.session.response.body).at_css("main .game-card__title").text).to eq("Friday")
    end
  end

  describe "the pages the name stays off (AC-2.8)" do
    it "is on no seat, join, stranger or results page and in no title, before or after a reveal" do
      created = create_game(power: "germany", name: "Quartzfield table")
      game = created.game
      id = game.public_id
      _seat, token = game.take_seat!("france")
      player = open_session
      player.get "/games/#{id}/seat-link", params: { token: token }
      pages = lambda do
        [ [ player, "/games/#{id}" ], [ player, "/games/#{id}/phases/1/orders" ], [ open_session, "/join/#{game.join_code}" ],
          [ open_session, "/join" ], [ open_session, "/games/#{id}" ], [ open_session, "/games/#{id}/host" ],
          [ created.session, "/games/#{id}/phases/1/results" ], [ player, "/games/#{id}/phases/1/results" ],
          [ created.session, "/games/#{id}/host/phases/1/results" ] ]
      end
      check = lambda do
        pages.call.each do |session, path|
          session.get path
          expect(session.response.body).not_to include("Quartzfield"), path
        end
      end

      check.call
      created.session.post "/games/#{id}/host/phases/1/reveal"
      player.get "/games/#{id}/phases/1/results"
      expect(player.response).to have_http_status(:ok) # the results pages are real from here, so the check below reads them
      check.call
    end
  end

  describe "the name is no oracle and no join-page text (AC-4.4, AC-4.5)" do
    it "gives a stranger the same page for a named game that exists and one that does not" do
      created = create_game(name: "Quartzfield table")

      [ "", "/host" ].each do |suffix|
        stranger_responses(created, suffix: suffix).each do |condition, (existing, missing)|
          expect(existing).to eq(missing), "#{condition} on #{suffix.inspect}: responses differ"
          expect(existing[1]).not_to include("Quartzfield")
        end
      end
    end

    it "is on no join page, with a code or without" do
      created = create_game(name: "Quartzfield table")
      code = created.game.join_code
      stranger = open_session

      [ [ :get, "/join" ], [ :get, "/join/#{code}" ], [ :post, "/join" ], [ :post, "/join/#{code}/seat" ], [ :get, "/join/NOSUCH" ] ].each do |verb, path|
        params = verb == :post ? { code: code, power: "france" } : {}
        stranger.public_send(verb, path, params: params)
        expect(stranger.response.body).not_to include("Quartzfield"), "#{verb} #{path}"
      end
    end
  end
end
