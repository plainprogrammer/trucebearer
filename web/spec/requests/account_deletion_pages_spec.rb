require "rails_helper"

# A person deletes their own account: the entry on the account page, the confirmation, the emailed code and the deletion
# (docs/behavior/access.md, "Deleting an account").
RSpec.describe "Deleting my account", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:ann) { make_account(email: "ann@example.org") }
  let(:bob) { make_account(email: "bob@example.org") }
  let(:cat) { make_account(email: "cat@example.org") }
  let(:phone) { sign_in_session(ann).first }

  def game_of(account, power = "england", name: nil) = Game.start!(host: account, power: power, name: name).game

  def claimed(game, power, account) = game.take_seat!(power).first.tap { |seat| seat.claim_by(account) }.reload

  # A running game Ann hosts, with France claimed by Bob and Germany held by nobody's account.
  let(:hosted) do
    game_of(ann, name: "Friday night").tap do |game|
      claimed(game, "france", bob)
      game.take_seat!("germany")
    end
  end

  def page(session = phone) = Nokogiri::HTML5(session.response.body)

  def words(session = phone) = page(session).at_css("main").text.squish

  def radios(session = phone) = page(session).css("input[type=radio]").map { |radio| [ radio["name"], radio["value"], radio.key?("checked") ] }

  def hidden(session = phone) = page(session).css("form[action='/account/delete'] input[type=hidden][name^=choice]").to_h { |input| [ input["name"], input["value"] ] }

  def ask(choices = {}, session: phone) = session.post("/account/delete/code", params: { choice: choices }.compact_blank)

  # Asks for a code with no mail server and reads it from the log, as the operator would.
  def code_for(account, choices = {}, session: phone)
    lines = capture_log { ask(choices, session: session) }
    lines[/Account deletion code for account #{account.id}: (\d{8})/, 1] or raise "no code was logged (#{session.response.status})"
  end

  def capture_log
    io = StringIO.new
    logger, Rails.logger = Rails.logger, ActiveSupport::Logger.new(io)
    yield
    io.string
  ensure
    Rails.logger = logger
  end

  def delete_with(code, choices = {}, session: phone)
    session.post "/account/delete", params: { deletion_code: code, choice: choices }.compact_blank
  end

  def stored = [ Account.order(:id).map(&:attributes), Game.order(:id).map(&:attributes), Seat.order(:id).map(&:attributes), Handover.count, Session.count ]

  def no_cache?(session = phone)
    session.response.headers["Cache-Control"].to_s.include?("no-store") && page(session).at_css("meta[name=turbo-cache-control][content=no-cache]").present?
  end

  describe "the account page" do
    it "offers it, after saying what goes" do
      phone.get "/account"

      expect(words).to include("Delete your account", "Your email address, name and passkeys are removed. Games keep their history.")
      expect(page.at_css("a[href='/account/delete']").text).to eq("Delete my account")
    end
  end

  describe "the confirmation" do
    it "says what goes, what stays and that it can't be undone, and writes nothing" do
      phone.get "/account"
      before = stored

      phone.get "/account/delete"

      expect(phone.response).to have_http_status(:ok)
      expect(page.at_css("h1").text).to eq("Delete your account?")
      expect(words).to include("This happens at once. It can't be undone.",
        "What goes Your email address, name and passkeys. Every phone and computer signed in to this account is signed out.",
        "What stays Games keep every order and result. Game names and the notes on board flags stay too.",
        "This server sends no email. The person who runs it can give you a code.")
      expect(words).not_to include("Your seats", "Games you host", "that's over", "backup")
      expect(page.at_css("button[type=submit]").text).to eq("Get a code")
      expect(page.at_css("a[href='/account']:not(.app-header__link)").text).to eq("Back")
      expect([ stored, DeletionCode.count, no_cache? ]).to eq([ before, 0, true ])
    end

    it "says where the code goes on a server that sends email" do
      with_mail_on { phone.get "/account/delete" }

      expect(words).to include("We'll email a code to ann@example.org to check it's you.")
      expect(page.at_css("button[type=submit]").text).to eq("Email me a code")
    end

    it "lists each seat the account claimed, which stays" do
      claimed(game_of(bob, name: "Autumn league"), "france", ann)

      phone.get "/account/delete"

      expect(words).to include("Your seats France in Autumn league. The seat stays. A phone that already holds it keeps playing. You can't open it on a new phone.")
      expect(words).not_to include("Games you host")
    end

    it "offers each running game's players by power and to retire it, with none chosen" do
      claimed(hosted, "italy", cat)
      name = "choice[#{hosted.public_id}]"

      phone.get "/account/delete"

      expect(words).to include("Games you host A game that's still going needs a host. Choose what happens to each.",
        "Friday night. Spring 1901 · Movement", "Hand it to France", "Hand it to Italy", "Retire it Ends for everyone, with no winner.",
        "The new host can reveal, step in for a seat and change the board, each recorded as now. Your own seat stays and plays on " \
        "from a phone that holds it. Only players who claimed their seat are listed.")
      expect(radios).to eq([ [ name, "france", false ], [ name, "italy", false ], [ name, "retire", false ] ])
      expect(words).not_to include("bob@example.org", "cat@example.org", "No other player")
    end

    it "offers to retire alone, and says why, when no other player has an account" do
      game = game_of(ann, name: "Friday night")
      claimed(game, "france", ann)
      game.take_seat!("germany")

      phone.get "/account/delete"

      expect(words).to include("No other player has an account, so you can only retire Friday night here. To keep it going, go back and ask a player to claim their seat.")
      expect(radios).to eq([ [ "choice[#{game.public_id}]", "retire", false ] ])
      expect(words).not_to include("The new host can reveal")
    end

    it "counts the games you hosted that are over, which stay with no host" do
      game_of(ann).retire!

      phone.get "/account/delete"
      expect(words).to include("1 game you hosted that's over stays, with no host.")
      expect(words).not_to include("Games you host ")

      finished = game_of(ann)
      finished.current_phase.reveal!
      finished.declare_draw!(1)
      phone.get "/account/delete"
      expect(words).to include("2 games you hosted that are over stay, with no host.")
    end

    it "asks no more queries for more seats or more finished games" do
      claimed(game_of(bob), "france", ann)
      game_of(ann).retire!
      phone.get "/account/delete"
      few = queries_during { phone.get "/account/delete" }

      3.times { claimed(game_of(bob), "france", ann) }
      3.times { game_of(ann).retire! }

      expect(queries_during { phone.get "/account/delete" }.size).to eq(few.size)
    end

    it "offers nothing but the emailed code to an account with passkeys" do
      ann.passkeys.create!(external_id: "abc", public_key: "def", sign_count: 0)

      phone.get "/account/delete"

      expect(words).not_to include("passkey to", "with a passkey")
      expect(page.css("main form").map { |form| form["action"] }).to eq([ "/account/delete/code" ])
      expect(page.css("main [data-controller]")).to be_empty
    end

    it "tells the only admin why, offers no way, and does nothing when posted to anyway" do
      ann.update!(admin: true)
      phone.get "/account/delete"
      before = stored
      expect(words).to include("You're the only admin of this server. Someone else must be made an admin first. The person who runs the server can do it.")
      expect(page.css("main form")).to be_empty

      ask
      expect([ phone.response.status, DeletionCode.count, page.css("main form").size ]).to eq([ 422, 0, 0 ])
      delete_with("00000000")
      expect([ phone.response.status, page.css("main form").size ]).to eq([ 422, 0 ])
      expect(stored).to eq(before)
    end

    it "sends a signed-out browser to sign in, on every route" do
      browser = open_session
      [ [ :get, "/account/delete" ], [ :post, "/account/delete" ], [ :get, "/account/delete/code" ], [ :post, "/account/delete/code" ] ].each do |verb, path|
        browser.public_send(verb, path)
        expect([ browser.response.status, redirect_path(browser) ]).to eq([ 303, "/sign-in" ]).or(eq([ 302, "/sign-in" ])), "#{verb} #{path}"
      end
    end
  end

  describe "asking for a code" do
    it "says to choose, and sends nothing, while a running game has no choice" do
      hosted

      ask

      expect(phone.response).to have_http_status(:unprocessable_content)
      expect(page.at_css(".banner--danger[role=alert]").text).to eq("Error: Choose what happens to each game.")
      expect([ DeletionCode.count, no_cache? ]).to eq([ 0, true ])
    end

    it "says something changed, and keeps the choices that stand, when one no longer does" do
      second = game_of(ann, name: "Second")
      ask({ hosted.public_id => "italy", second.public_id => "retire" })

      expect(page.at_css(".banner--danger[role=alert]").text).to eq("Error: Something changed. Check your choices.")
      expect(radios.select(&:last)).to eq([ [ "choice[#{second.public_id}]", "retire", true ] ])
      expect(DeletionCode.count).to eq(0)
    end

    it "mails one and goes to the code page, carrying the choices" do
      with_mail_on { ask({ hosted.public_id => "france" }) }

      expect([ phone.response.status, redirect_path(phone), ActionMailer::Base.deliveries.size ]).to eq([ 303, "/account/delete/code", 1 ])
      with_mail_on { phone.follow_redirect! }
      expect(page.at_css("h1").text).to eq("Check your email")
      expect(words).to include("We sent an 8-digit code to ann@example.org. It works once, for 15 minutes.",
        "Typing it and pressing the button deletes your account.")
      expect(hidden).to eq({ "choice[#{hosted.public_id}]" => "france" })
      form = page.at_css("form[action='/account/delete']")
      expect([ form["data-session-change"], form.at_css("button[type=submit]").text ]).to eq([ "true", "Delete my account" ])
      again = page.at_css("main form[action='/account/delete/code']")
      expect([ again["data-session-change"], again.at_css("button").text, again.at_css("input[name='choice[#{hosted.public_id}]']")["value"] ]).to eq([ nil, "Send again", "france" ])
      expect([ page.at_css("main a[href='/account/delete']").text, no_cache? ]).to eq([ "Back", true ])
    end

    it "sends the code page back to the confirmation once a choice no longer stands" do
      hosted
      code_for(ann, { hosted.public_id => "france" })
      hosted.seats.find_by!(power: "france").update!(account_id: nil)

      phone.get "/account/delete/code", params: { choice: { hosted.public_id => "france" } }

      expect([ phone.response.status, redirect_path(phone) ]).to eq([ 303, "/account/delete" ])
    end

    it "says to ask the operator on a server with no mail" do
      code_for(ann)
      phone.follow_redirect!

      expect([ page.at_css("h1").text, page.at_css("title").text ]).to all(include("Enter your code"))
      expect(words).to include("This server sends no email. Ask the person who runs it for the code.")
      expect(words).not_to include("We sent", "ann@example.org.", "Check your email", "Send again")
      expect(page.at_css("main form[action='/account/delete/code'] button").text).to eq("Get a new code")
    end

    it "carries on only choices for games the account runs, whatever is posted" do
      hosted
      theirs = game_of(bob)

      ask({ hosted.public_id => "retire", theirs.public_id => "retire", "zzzzzzzzzzzz" => "france", "junk" => "x" })
      expect(URI(phone.response.location).query).to eq({ choice: { hosted.public_id => "retire" } }.to_query)

      [ { choice: "x" }, { choice: [ "x" ] }, { choice: { hosted.public_id => [ "retire" ] } } ].each do |params|
        phone.post "/account/delete/code", params: params
        expect(phone.response).to have_http_status(:unprocessable_content), params.inspect
      end
    end

    it "shows no code page without a code that works, to the only admin, or with a choice missing" do
      phone.get "/account/delete/code"
      expect(redirect_path(phone)).to eq("/account/delete")

      code_for(ann)
      hosted
      phone.get "/account/delete/code"
      expect(redirect_path(phone)).to eq("/account/delete")

      ann.update!(admin: true)
      phone.get "/account/delete/code", params: { choice: { hosted.public_id => "retire" } }
      expect(redirect_path(phone)).to eq("/account/delete")

      ann.update!(admin: false)
      travel 16.minutes
      phone.get "/account/delete/code", params: { choice: { hosted.public_id => "retire" } }
      expect(redirect_path(phone)).to eq("/account/delete")
    end

    it "is limited to 5 in 15 minutes, and answers too many tries past the day's 20 or its wrong tries" do
      5.times { ask }
      ask
      expect(phone.response).to have_http_status(:too_many_requests)
      expect(DeletionCode.count).to eq(5)

      Rails.cache.clear
      15.times { DeletionCode.issue!(ann) }
      ask
      expect([ phone.response.status, DeletionCode.count ]).to eq([ 429, 20 ])

      other = sign_in_session(bob).first
      10.times { DeletionCode.right?(bob, "0") }
      DeletionCode.issue!(bob)
      10.times { DeletionCode.right?(bob, "0") }
      ask(session: other)
      expect(other.response).to have_http_status(:too_many_requests)
    end

    it "is limited to 10 in 3 minutes for one client, across accounts" do
      sessions = [ phone, sign_in_session(bob).first, sign_in_session(cat).first ]
      10.times { |i| ask(session: sessions[i % 3]) }
      ask(session: sessions[1])

      expect(sessions[1].response).to have_http_status(:too_many_requests)
    end
  end

  describe "deleting" do
    it "deletes with the choices carried from the confirmation, signs out and says goodbye" do
      seat_game = game_of(bob)
      mine, token = seat_game.take_seat!("france")
      mine.claim_by(ann)
      phone.get "/games/#{seat_game.public_id}/seat-link", params: { token: token }
      choices = { hosted.public_id => "france" }
      code = code_for(ann, choices)

      delete_with(" #{code[0, 4]} #{code[4, 4]} ", choices)

      expect([ phone.response.status, redirect_path(phone) ]).to eq([ 303, "/" ])
      expect(Account.where(id: ann.id)).to be_empty
      expect(hosted.reload.host_account_id).to eq(bob.id)
      expect(phone.cookies["account_session"]).to be_blank
      expect(phone.cookies["seat_#{seat_game.public_id}"]).to be_present
      phone.follow_redirect!
      expect(words).to include("Your account is deleted. If your phone saved a passkey for this server, you can remove it in the phone's settings.")
      expect(page.css("a[href='/account']")).to be_empty
    end

    it "retires what was chosen to be retired" do
      code = code_for(ann, { hosted.public_id => "retire" })

      delete_with(code, { hosted.public_id => "retire" })

      expect(hosted.reload).to have_attributes(host_account_id: nil)
      expect(hosted.retired_at).to be_present
    end

    it "deletes nothing without the right code, whatever else the browser holds" do
      expired = code_for(ann)
      travel 16.minutes
      others = code_for(bob, session: sign_in_session(bob).first)
      _link, _token, sign_in_code = SignInLink.issue!(ann.email)
      live = code_for(ann)
      before = stored

      [ nil, "", "00000000" == live ? "00000001" : "00000000", expired, others, sign_in_code ].each do |typed|
        delete_with(typed)
        expect([ phone.response.status, page.at_css("[role=alert]")&.text ]).to eq([ 422, "That code didn't work." ]), typed.inspect
        expect(no_cache?).to be(true)
      end
      phone.post "/account/delete", params: { credential: { id: "abc" } }
      expect(phone.response).to have_http_status(:unprocessable_content)
      phone.post "/account/delete"
      expect(phone.response).to have_http_status(:unprocessable_content)

      expect(stored).to eq(before)
    end

    it "stops a guesser after the day's tries, the right code included" do
      code = code_for(ann)
      wrong = code == "00000000" ? "00000001" : "00000000"
      10.times { delete_with(wrong) }
      Rails.cache.clear

      delete_with(code)

      expect(phone.response).to have_http_status(:unprocessable_content)
      expect(Account.where(id: ann.id)).to exist
    end

    it "is limited to 10 entries in 3 minutes for one client" do
      10.times { delete_with("0") }
      delete_with("0")

      expect(phone.response).to have_http_status(:too_many_requests)
    end

    it "changes nothing and keeps the code when a choice no longer stands" do
      hosted
      code = code_for(ann, { hosted.public_id => "france" })
      hosted.seats.find_by!(power: "france").update!(account_id: nil)
      before = stored

      delete_with(code, { hosted.public_id => "france" })

      expect(phone.response).to have_http_status(:unprocessable_content)
      expect(page.at_css(".banner--danger[role=alert]").text).to eq("Error: Something changed. Check your choices.")
      expect(radios.map { |_name, value, _checked| value }).to eq([ "retire" ])
      expect(stored).to eq(before)

      delete_with(code, { hosted.public_id => "retire" })
      expect(redirect_path(phone)).to eq("/")
    end

    it "says something changed for a game that is new since the code was asked for" do
      code = code_for(ann)
      game_of(ann)

      delete_with(code)

      expect(page.at_css(".banner--danger[role=alert]").text).to eq("Error: Something changed. Check your choices.")
      expect(Account.where(id: ann.id)).to exist
    end
  end
end
