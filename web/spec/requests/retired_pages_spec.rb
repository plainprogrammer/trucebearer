require "rails_helper"
require_relative "../support/rules_helpers"
require_relative "../support/results_fixtures"

# What the pages of a retired game show (docs/behavior/phase-lifecycle.md, "Retiring a game").
RSpec.describe "The pages of a retired game", type: :request do
  include RulesHelpers
  include ResultsFixtures
  include ActiveSupport::Testing::TimeHelpers

  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:host) { created.session }
  let!(:france_and_token) { game.take_seat!("france") }
  let(:france) { france_and_token.first }
  let(:france_phone) { open_session.tap { |session| session.get "/games/#{id}/seat-link", params: { token: france_and_token.last } } }
  let(:line) { "The host retired this game on 5 Jan 2027." }
  let(:centers) { RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym) }

  def retire! = travel_to(Time.utc(2027, 1, 5, 20, 47)) { game.retire! }

  def read_page(session, path)
    session.get path
    expect(session.response).to have_http_status(:ok), "#{path}: #{session.response.status}"
    Nokogiri::HTML5(session.response.body)
  end

  def seat_page = read_page(france_phone, "/games/#{id}")

  def host_page = read_page(host, "/games/#{id}/host")

  def history(session) = read_page(session, "/games/#{id}/history")

  def retired_lines(page) = page.css("[data-retired]").map { |banner| banner.text.squish }

  def ending(page) = page.css("[data-game-over], [data-standing-draw], .sc-table")

  def links(page) = page.css("main a").map { |a| a["href"] }

  def hold(power, at) = json_of(rules_order(:hold, power, at))

  def reveal_first!
    france.save_orders!(game.open_phase, { "par" => hold(:france, :par) }, submit: true)
    game.open_phase.reveal!
  end

  def reveal_second!
    france.save_orders!(game.open_phase, { "par" => hold(:france, :par) }, submit: true)
    game.open_phase.reveal!
  end

  def win!
    reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |center| [ center, :england ] })
  end

  describe "the seat page of a retired unfinished game" do
    before do
      reveal_first!
      reveal_second!
      host.post "/games/#{id}/host/seats/france/phases/3/step-in"
      host.delete "/games/#{id}/host/seats/france/step-in"
      game.edit_position!(3, { "action" => "unit_removed", "province" => "mos" })
      game.flag_board!(france, 3, "Belgium")
    end

    it "keeps what was public and drops everything that plays" do
      before = seat_page
      expect(before.text).to include("The host entered your orders at").and include("The host changed the board at")
      expect(before.at_css("#enter-orders")).to be_present

      retire!
      page = seat_page

      expect(page.at_css("h1").text).to include("France")
      expect(page.at_css(".phase-header__title")).to be_present
      expect(retired_lines(page)).to eq([ line ])
      expect(page.text).to include("The host entered your orders at")
      expect(links(page)).to include("/games/#{id}/history", "/games/#{id}/phases/1/results")
      expect(page.css("[data-results]").size).to eq(1)
      expect(page.css("#enter-orders, [data-seat-status], .seat-status, .board-check")).to be_empty
      expect(page.text).not_to include("The host changed the board", "units ordered", "Keep this page", "Check the board")
      expect(ending(page)).to be_empty
    end

    it "keeps the claim line and the host's way to the host page" do
      retire!

      expect(links(read_page(host, "/games/#{id}"))).to include("/games/#{id}/host")
    end
  end

  it "shows no reopening notice on a game retired with a reopened phase" do
    reveal_first!
    game.reopen_latest!(1)
    expect(seat_page.text).to include("reopened")
    retire!

    page = seat_page

    expect(page.text).not_to include("reopened")
    expect(page.css("[data-results]")).to be_empty
    expect(retired_lines(page)).to eq([ line ])
    expect(host_page.text).not_to include("reopened")
  end

  describe "the host page of a retired game" do
    before do
      reveal_first!
      game.flag_board!(france, 2, "Belgium")
    end

    it "keeps the results, the history link and the seats, with no control left" do
      before = host_page
      expect(before.css(".qr-card, .join-code").size).to eq(2) # so the absence below would notice them
      retire!
      page = host_page

      expect(retired_lines(page)).to eq([ line ])
      expect(page.css("[data-results]").size).to eq(1)
      expect(links(page)).to include("/games/#{id}/history")
      expect(page.css(".host-section .list li").size).to eq(7)
      expect(page.css(".host-section .list a")).to be_empty
      expect(links(page).grep(%r{/(reveal|reopen|draw|retire|close|reissue|step-in|position)})).to be_empty
      expect(page.css("main form").map { |form| form["action"] }).to all(end_with("/step-in"))
      expect(page.css(".qr-card, .join-code")).to be_empty
      expect(page.text).to include("Joining is closed.")
      expect(page.text).not_to include("/join/", "Submitted", "Belgium", "Step into a seat", "Who has submitted")
    end
  end

  describe "a game that had already ended" do
    it "keeps a win beside the line on the seat, host and history pages" do
      france_phone
      win!
      retire!

      [ seat_page, host_page, history(france_phone), history(host) ].each do |page|
        expect(page.css("[data-game-over]").map { |banner| banner.text.squish }).to eq([ "Game over: England won with #{centers.size} supply centers." ])
        expect(page.css(".sc-table")).to be_present
      end
      expect(retired_lines(seat_page)).to eq([ line ])
      expect(retired_lines(host_page)).to eq([ line ])
    end

    it "keeps a draw beside the line, with the draw row and the standings" do
      reveal_first!
      game.declare_draw!(1)
      retire!

      expect(seat_page.css("[data-game-over]").map { |banner| banner.text.squish }).to eq([ "Game over: the table agreed a draw." ])
      [ seat_page, host_page ].each { |page| expect([ page.css(".sc-table").size, retired_lines(page) ]).to eq([ 1, [ line ] ]) }
      page = history(france_phone)
      expect(page.css("[data-retirement], [data-standing-draw], .sc-table").map(&:name)).to eq(%w[section section table])
    end
  end

  it "shows no ending on any page of a game retired with neither winner nor draw" do
    reveal_first!
    retire!

    [ seat_page, host_page, history(france_phone), history(host), read_page(france_phone, "/games/#{id}/phases/1/results"), read_page(host, "/games/#{id}/host/phases/1/results") ].each do |page|
      expect(ending(page)).to be_empty
      expect(page.text).not_to include("Game over", "The game is over.", "Final standings")
    end
  end

  it "puts the line on the results pages and the replaced results" do
    reveal_first!
    game.reopen_latest!(1)
    game.open_phase.reveal!
    retire!

    [ [ france_phone, "/games/#{id}/phases/1/results" ], [ host, "/games/#{id}/host/phases/1/results" ],
      [ france_phone, "/games/#{id}/phases/1/replaced/1" ], [ host, "/games/#{id}/phases/1/replaced/1" ] ].each do |session, path|
      expect(retired_lines(read_page(session, path))).to eq([ line ]), path
    end
  end

  describe "the history" do
    it "says first when the host retired it, to the host and a seat" do
      reveal_first!
      retire!

      [ france_phone, host ].each do |session|
        page = history(session)
        expect(page.css("[data-history] [data-retirement], [data-history] [data-timeline]").map(&:name)).to eq(%w[section ol])
        expect(page.at_css("[data-retirement]").text.squish).to eq("The host retired the game at 8:47 PM UTC on 5 Jan 2027.")
      end
    end

    it "still says no phase has been revealed for a game retired before its first reveal" do
      retire!

      [ france_phone, host ].each do |session|
        page = history(session)
        expect(page.at_css("[data-retirement]")).to be_present
        expect(page.text).to include("No phase has been revealed yet.")
      end
    end

    it "keeps the host's block of the unrevealed phase, which a seat does not see" do
      host.post "/games/#{id}/host/seats/france/phases/1/step-in"
      retire!

      expect(history(host).at_css("[data-open-block]").text.squish).to include("The host stepped in for France")
      expect(history(france_phone).at_css("[data-open-block]")).to be_nil
      expect(history(france_phone).text).not_to include("stepped in")
    end

    it "draws no retirement row for a game that is not retired" do
      expect(history(france_phone).at_css("[data-retirement]")).to be_nil
    end
  end

  {
    "never revealed" => -> { },
    "unfinished" => -> { reveal_first! },
    "reopened" => -> { reveal_first!; game.reopen_latest!(1) },
    "won" => -> { win! },
    "drawn" => -> { reveal_first!; game.declare_draw!(1) }
  }.each do |stage, arrange|
    it "no page of a retired game carries a signed stream name (#{stage})" do
      france_phone
      instance_exec(&arrange)
      retire!
      paths = [ [ france_phone, "/games/#{id}" ], [ host, "/games/#{id}/host" ], [ france_phone, "/games/#{id}/history" ], [ host, "/games/#{id}/history" ] ]
      latest = game.history.last
      paths += [ [ france_phone, "/games/#{id}/phases/#{latest.number}/results" ], [ host, "/games/#{id}/host/phases/#{latest.number}/results" ] ] if latest

      paths.each do |session, path|
        page = read_page(session, path)
        expect(page.css("turbo-cable-stream-source")).to be_empty, path
        expect(session.response.body).not_to include("signed-stream-name"), path
      end
    end
  end

  it "keeps a results address for the unrevealed phase the stranger response, and sends a reopened one home" do
    reveal_first!
    retire!
    france_phone.get "/games/#{id}/phases/2/results"
    expect(france_phone.response).to have_http_status(:not_found)

    other = create_game(power: "england")
    other.game.open_phase.reveal!
    other.game.reopen_latest!(1)
    other.game.retire!
    other.session.get "/games/#{other.game.public_id}/phases/1/results"
    expect(other.session.response.location).to eq("http://www.example.com/games/#{other.game.public_id}")
    other.session.get "/games/#{other.game.public_id}/host/phases/1/results"
    expect(other.session.response.location).to eq("http://www.example.com/games/#{other.game.public_id}/host")
  end

  it "lets a seat holder come back, claim the seat and release it" do
    reveal_first!
    retire!
    account = make_account(email: unique_email)
    france_phone.cookies["account_session"] = sign_in_session(account).first.cookies["account_session"]

    expect(seat_page.at_css("h1").text).to include("France")
    france_phone.post "/games/#{id}/seat/claim"
    expect(france.reload.account_id).to eq(account.id)
    france_phone.delete "/account/seats/#{id}"
    expect(france.reload.account_id).to be_nil
  end
end
