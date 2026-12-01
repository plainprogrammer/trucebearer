require "rails_helper"
require_relative "../support/results_fixtures"

# Spec 049 Story 2: a seat raises the "This doesn't match the table" flag, and sees what became of it.
RSpec.describe "Raising a board flag", type: :request do
  include ResultsFixtures

  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "germany") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let!(:france_and_token) { game.take_seat!("france") }
  let(:france) { open_session.tap { |session| session.get "/games/#{id}/seat-link", params: { token: france_and_token.last } } }
  let(:host) { created.session }
  let(:path) { "/games/#{id}/phases/1/board-flag" }

  def page(session = france) = Nokogiri::HTML5(session.response.body)
  def section(session = france) = page(session).at_css("section.board-check")
  def banners(session = france) = page(session).css(".banner").map { |banner| banner.text.squish }
  def raise_flag(note = "My fleet is in Gascony", session: france) = session.post(path, params: { flag: { note: note } })

  it "writes one open flag for the seat and the open phase, and the page then says so, with no form (AC-2.1)" do
    raise_flag

    expect(france.response).to have_http_status(:see_other)
    expect(URI(france.response.location).path).to eq("/games/#{id}")
    flag = BoardFlag.sole
    expect(flag).to have_attributes(note: "My fleet is in Gascony", cleared_at: nil, phase: game.current_phase, seat: game.seats.find_by(power: "france"))

    france.follow_redirect!
    expect(banners.join).to match(/You told the host at \d{1,2}:\d{2} (AM|PM) [A-Z]+ that this doesn't match the table\./)
    expect(section.text).to include('Your note: "My fleet is in Gascony"')
    expect(section.at_css("form")).to be_nil
  end

  it "shows the form, with its label, hint and button, when no flag is open (AC-2.1)" do
    france.get "/games/#{id}"

    form = section.at_css("form")
    expect(form["action"]).to eq(path)
    expect(form["method"]).to eq("post")
    expect(form.at_css("label").text).to eq("What looks wrong? (optional)")
    input = form.at_css("input[name='flag[note]']")
    expect(input["maxlength"]).to eq("140")
    expect(form.at_css("##{input['aria-describedby']}").text).to eq("One line, up to 140 characters. Don't write your orders here.")
    expect(form.at_css("button").text.squish).to eq("This doesn't match the table")
  end

  it "stores no note for a blank one and a one-line note for a many-line one (AC-2.2)" do
    raise_flag("   ")
    expect(BoardFlag.last.note).to be_nil

    BoardFlag.last.end!("dismissed", Time.current)
    raise_flag("my fleet\n is   wrong")
    expect(BoardFlag.last.note).to eq("my fleet is wrong")

    BoardFlag.last.end!("dismissed", Time.current)
    france.post path
    expect(BoardFlag.last.note).to be_nil
  end

  it "refuses a note of 141 characters in a danger banner, writes nothing and does not echo it, and takes 140 (AC-2.3)" do
    raise_flag("x" * 141)
    expect(france.response).to have_http_status(:see_other)
    france.follow_redirect!

    expect(BoardFlag.count).to eq(0)
    expect(page(france).css(".banner--danger").map { |banner| banner.text.squish }.join).to include("Keep the note to 140 characters.")
    expect(france.response.body).not_to include("x" * 141)

    raise_flag("x" * 140)
    expect(BoardFlag.count).to eq(1)
  end

  it "refuses a second flag while one is open, from a double tap or a forged form, and a new one after an ending (AC-2.4)" do
    raise_flag
    raise_flag("again")
    france.follow_redirect!

    expect(BoardFlag.count).to eq(1)
    expect(BoardFlag.sole.note).to eq("My fleet is in Gascony")
    expect(banners.join).to match(/You already told the host at \d{1,2}:\d{2} (AM|PM) [A-Z]+\./)

    BoardFlag.sole.end!("dismissed", Time.current)
    raise_flag("again")
    expect(BoardFlag.count).to eq(2)
  end

  it "answers a phase revealed since the page was drawn, and an over game, with the revealed sentence and writes nothing (AC-2.5)" do
    game.current_phase.reveal!

    raise_flag
    expect(france.response).to have_http_status(:see_other)
    france.follow_redirect!

    expect(banners.join).to include("That phase was already revealed. Nothing was sent to the host.")
    expect(BoardFlag.count).to eq(0)
  end

  it "answers a flag in an over game with the revealed sentence, on the page that says Game over (AC-2.5)" do
    centers = RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym)
    reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |center| [ center, :germany ] })

    raise_flag
    expect(france.response).to have_http_status(:see_other)
    france.follow_redirect!

    expect(banners.join).to include("That phase was already revealed. Nothing was sent to the host.")
    expect(page.at_css("[data-game-over]")).not_to be_nil
    expect(BoardFlag.count).to eq(0)
  end

  it "answers a phase a reopening removed after the check with the taken-back sentence (AC-2.5)" do
    allow_any_instance_of(Game).to receive(:flag_board!).and_raise(Phase::Gone) # rubocop:disable RSpec/AnyInstance

    raise_flag
    france.follow_redirect!

    expect(banners.join).to include("That phase was taken back. Nothing was sent to the host.")
    expect(BoardFlag.count).to eq(0)
  end

  it "is the stranger response for a number above the latest phase, an unknown one and a malformed one (AC-2.5)" do
    %w[2 9 01 1.5 abc].each do |number|
      france.post "/games/#{id}/phases/#{number}/board-flag", params: { flag: { note: "x" } }
      expect(france.response).to have_http_status(:not_found), number
    end
    expect(BoardFlag.count).to eq(0)
  end

  it "is the stranger response for a stranger, a host browser with no seat, and another game's seat, and writes nothing (AC-2.6)" do
    other = create_game(power: "italy")
    host_only = open_session.tap { |session| session.get "/games/#{id}/host-link", params: { token: created.host_token } }
    sessions = [ open_session, host_only, other.session ]

    sessions.each do |session|
      session.post path, params: { flag: { note: "x" } }
      expect(session.response).to have_http_status(:not_found)
    end
    expect(BoardFlag.count).to eq(0)
  end

  it "sends a host browser that holds a foreign seat's cookie to the step-in page and writes nothing (AC-2.6)" do
    both = open_session # the seat cookie first, then the host cookie: a browser that is the host's and holds France's seat
    both.get "/games/#{id}/seat-link", params: { token: france_and_token.last }
    both.get "/games/#{id}/host-link", params: { token: created.host_token }

    both.post path, params: { flag: { note: "x" } }

    expect(both.response).to have_http_status(:see_other)
    expect(URI(both.response.location).path).to include("step-in")
    expect(BoardFlag.count).to eq(0)
  end

  it "escapes a note that holds markup (AC-2.7)" do
    raise_flag("<script>alert(1)</script>")
    france.follow_redirect!

    expect(france.response.body).not_to include("<script>alert(1)</script>")
    expect(section.text).to include("<script>alert(1)</script>")
  end

  it "raises the host's own seat's flag like any seat's (AC-2.9)" do
    host.post path, params: { flag: { note: "mine" } }

    expect(BoardFlag.sole.seat).to eq(game.host_seat)
    expect(BoardFlag.sole.power).to eq("germany")
  end

  it "filters the note from the log (AC-2.10)" do
    seen = nil
    callback = ->(*, payload) { seen = payload[:params] }

    ActiveSupport::Notifications.subscribed(callback, "process_action.action_controller") do
      raise_flag("A PAR - BUR")
    end

    expect(seen["flag"]["note"]).to eq("[FILTERED]")
  end
end
