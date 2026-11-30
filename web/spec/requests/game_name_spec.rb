require "rails_helper"

# Spec 121: an optional name for a game, from the create form to the host page.
RSpec.describe "Naming a game", type: :request do
  # The passphrase variable must be set, or `GamesController` answers 403 (spec 021 AC-1.6).
  around { |example| with_passphrase { example.run } }

  def post_game(name:, power: "england", passphrase: GameFlow::PASSPHRASE, session: open_session)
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
    before { get "/games/new" }

    it "has one optional name field with its label, limit and hint, between the passphrase and the power tiles" do
      doc = Nokogiri::HTML5(response.body)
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
      session = open_session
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
      session = open_session
      refused(name: "Friday group", passphrase: "wrong", session: session)

      expect(session.response).to have_http_status(:unprocessable_content)
      expect(session.response.body).to include("That passphrase isn&#39;t right.")
      expect(field(session)["value"]).to eq("Friday group")
    end

    it "shows the passphrase message and no name message for a wrong passphrase and a long name" do
      session = open_session
      refused(name: "x" * 41, passphrase: "wrong", session: session)

      expect(session.response.body).to include("That passphrase isn&#39;t right.")
      expect(session.response.body).not_to include("Keep the name")
    end

    it "shows the power message and keeps the valid name in the field" do
      session = open_session
      refused(name: "Friday group", power: "", session: session)

      expect(session.response.body).to include("Pick one of the seven powers.")
      expect(field(session)["value"]).to eq("Friday group")
    end

    it "shows the power message, not the name message, for no power and a long name" do
      session = open_session
      refused(name: "x" * 41, power: "", session: session)

      expect(session.response.body).to include("Pick one of the seven powers.")
      expect(session.response.body).not_to include("Keep the name")
    end

    it "still answers every kind of wrong passphrase alike when the same name is posted each time (spec 021 AC-1.4)" do
      without_token = ->(body) { body.gsub(/(authenticity_token|csrf-token)[^>]*>/, "") }
      session = open_session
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
      session = open_session
      refused(name: "x" * 100_000, session: session)

      expect(session.response).to have_http_status(:unprocessable_content)
      expect(session.response.body).to include("Keep the name to 40 characters or fewer.")
      expect(field(session)["value"]).to eq("x" * 40)
      expect(session.response.body.bytesize).to be < 50_000
    end
  end

  describe "a name that is not text (AC-1.10)" do
    it "is no name when it arrives as an array" do
      open_session.post "/games", params: { passphrase: GameFlow::PASSPHRASE, power: "england", name: [ "Friday group" ] }

      expect(Game.count).to eq(1)
      expect(Game.last.name).to be_nil
    end

    it "is no name when it arrives as a hash" do
      open_session.post "/games", params: { passphrase: GameFlow::PASSPHRASE, power: "england", name: { "a" => "Friday group" } }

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
end
