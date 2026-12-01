require "rails_helper"
require_relative "../support/results_fixtures"

# Spec 049 Story 3: the host's banner for each open flag, and Dismiss.
RSpec.describe "The host's flag banner", type: :request do
  include ResultsFixtures

  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "germany") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let!(:france_and_token) { game.take_seat!("france") }
  let!(:england_and_token) { game.take_seat!("england") }
  let(:host) { created.session }
  let(:france) { phone(france_and_token.last) }
  let(:england) { phone(england_and_token.last) }

  def phone(token) = open_session.tap { |session| session.get "/games/#{id}/seat-link", params: { token: token } }
  def page(session = host) = Nokogiri::HTML5(session.response.body)
  def blocks = page.css(".drift-flag")
  def flag_for(session, note = nil) = session.post("/games/#{id}/phases/1/board-flag", params: { flag: { note: note } })
  def dismiss_path(flag, number = 1) = "/games/#{id}/host/phases/#{number}/board-flags/#{flag.id}/dismiss"
  def banner_texts(session = host) = page(session).css(".banner").map { |banner| banner.text.squish }

  it "names the power, the time and the note, and offers the editor and Dismiss (AC-3.1)" do
    flag_for(france, "My fleet is in Gascony")

    host.get "/games/#{id}/host"

    block = blocks.sole
    expect(block.at_css(".banner--warning").text.squish).to match(/France says the board doesn't match the table \(flagged at \d{1,2}:\d{2} (AM|PM) [A-Z]+\)\./)
    expect(block.text).to include('Note: "My fleet is in Gascony"')
    expect(block.text).to include("Fixing a unit or supply center of France clears this flag. Dismiss it if the board is right.")
    expect(block.at_css("a[href='/games/#{id}/host/phases/1/position']").text).to eq("Edit the board")
    form = block.at_css("form")
    expect(form["action"]).to eq(dismiss_path(BoardFlag.sole))
    expect(form.at_css("button").text.squish).to eq("Dismiss")
  end

  it "draws no note line when the flag has none (AC-3.1)" do
    flag_for(france)

    host.get "/games/#{id}/host"

    expect(blocks.sole.text).not_to include("Note:")
  end

  it "draws one block for each open flag, in power order (AC-3.2)" do
    flag_for(france)
    flag_for(england)

    host.get "/games/#{id}/host"

    expect(blocks.map { |block| block.at_css(".banner").text.squish[/\AWarning: (\w+)/, 1] }).to eq(%w[England France])
  end

  it "draws nothing with no flag, or with only an ended one (AC-3.3)" do
    host.get "/games/#{id}/host"
    expect(blocks).to be_empty

    flag_for(france)
    BoardFlag.sole.end!("dismissed", Time.current)
    host.get "/games/#{id}/host"
    expect(blocks).to be_empty
  end

  it "shows no other seat's page or message a trace of the flag or its note, and shows the host's own pages and the flagging seat's page (AC-3.4, spec 171)" do
    flag_for(france, "my-secret-note")

    [ [ england, "/games/#{id}" ], [ england, "/games/#{id}/phases/1/orders" ] ].each do |session, path|
      session.get path
      expect(session.response.body).not_to include("my-secret-note"), path
      expect(session.response.body).not_to include("drift-flag"), path
    end
    france.get "/games/#{id}"
    expect(france.response.body).to include("my-secret-note") # its own page shows its own flag
    host.get "/games/#{id}/host/phases/1/reveal"
    expect(host.response.body).to include("my-secret-note") # the host's reveal screen warns of the flag (spec 171)
    expect(host.response.body).to include("drift-flag")
  end

  it "ends the flag as dismissed, says so, keeps the board and the orders, and tells the seat (AC-3.5)" do
    flag_for(france, "x")
    flag = BoardFlag.sole
    before = game.current_phase.position.to_h

    host.post dismiss_path(flag)

    expect(host.response).to have_http_status(:see_other)
    expect(URI(host.response.location).path).to eq("/games/#{id}/host")
    expect(flag.reload).to have_attributes(cleared_by: "dismissed")
    expect(flag.cleared_at).not_to be_nil
    host.follow_redirect!
    expect(banner_texts.join).to include("Dismissed France's flag. The board is unchanged.")
    expect(blocks).to be_empty
    expect(game.current_phase.reload.position.to_h).to eq(before)

    france.get "/games/#{id}"
    text = page(france).text.squish
    expect(text).to match(/The host looked at your flag at \d{1,2}:\d{2} (AM|PM) [A-Z]+ and left the board as it is\. If it still doesn't match, tell the host\./)
    expect(page(france).at_css("section.board-check form")).not_to be_nil
  end

  it "writes nothing for a flag already ended, or an id that names no flag of this game (AC-3.6)" do
    flag_for(france)
    flag = BoardFlag.sole
    flag.end!("edit", Time.current)

    host.post dismiss_path(flag)
    host.follow_redirect!
    expect(banner_texts.join).to include("That flag was already cleared.")
    expect(flag.reload.cleared_by).to eq("edit")

    host.post "/games/#{id}/host/phases/1/board-flags/999999/dismiss"
    host.follow_redirect!
    expect(banner_texts.join).to include("That flag was already cleared.")
  end

  it "is the stranger response for a seat, a stranger, another game's host, and a number or id that is not digits (AC-3.7)" do
    flag_for(france)
    flag = BoardFlag.sole
    other = create_game(power: "italy")

    [ france, england, open_session, other.session ].each do |session|
      session.post dismiss_path(flag)
      expect(session.response).to have_http_status(:not_found)
    end
    %w[01 1.5 abc].each do |number|
      host.post dismiss_path(flag, number)
      expect(host.response).to have_http_status(:not_found), number
    end
    %w[0 01 abc 1.5].each do |bad|
      host.post "/games/#{id}/host/phases/1/board-flags/#{bad}/dismiss"
      expect(host.response).to have_http_status(:not_found), bad
    end
    expect(flag.reload.cleared_at).to be_nil
  end

  it "answers a revealed phase, a removed phase and an over game without writing (AC-3.7)" do
    flag_for(france)
    flag = BoardFlag.sole

    allow_any_instance_of(Game).to receive(:dismiss_board_flag!).and_raise(Phase::Gone) # rubocop:disable RSpec/AnyInstance
    host.post dismiss_path(flag)
    host.follow_redirect!
    expect(banner_texts.join).to include("That phase was taken back.")
    allow_any_instance_of(Game).to receive(:dismiss_board_flag!).and_call_original # rubocop:disable RSpec/AnyInstance

    game.current_phase.reveal!
    host.post dismiss_path(flag)
    host.follow_redirect!
    expect(banner_texts.join).to include("That phase was already revealed.")
    expect(flag.reload.cleared_at).to be_nil

    centers = RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym)
    reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |center| [ center, :germany ] })
    host.post dismiss_path(flag, 2)
    expect(host.response).to have_http_status(:see_other)
    expect(URI(host.response.location).path).to eq("/games/#{id}/host")
    host.follow_redirect!
    expect(banner_texts.join).not_to match(/flag|phase was/i)
    expect(flag.reload.cleared_at).to be_nil
  end

  it "cannot end a newer flag of the same seat through a stale banner (AC-3.8)" do
    flag_for(france, "first")
    first = BoardFlag.sole
    host.get "/games/#{id}/host" # the banner the host is looking at
    first.end!("edit", Time.current) # what a French edit does (the edit's own request spec covers it, spec 049 AC-4.1)
    flag_for(france, "second")
    second = BoardFlag.where(cleared_at: nil).sole

    host.post dismiss_path(first)
    host.follow_redirect!

    expect(banner_texts.join).to include("That flag was already cleared.")
    expect(second.reload.cleared_at).to be_nil
    expect(first.reload.cleared_by).to eq("edit")
  end
end
