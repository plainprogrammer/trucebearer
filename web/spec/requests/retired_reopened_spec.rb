require "rails_helper"
require_relative "../support/rules_helpers"

# A phase that was reopened and never revealed again gives its public record back when the game is retired, and nothing made
# after the reveal it replaced (docs/behavior/secrecy.md, "A retired game").
RSpec.describe "The reopened phase of a retired game", type: :request do
  include RulesHelpers
  include ActiveSupport::Testing::TimeHelpers

  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:host) { created.session }
  let(:england) { game.seats.find_by(power: "england") }
  let!(:france_and_token) { game.take_seat!("france") }
  let(:france) { france_and_token.first }
  let!(:italy) { game.take_seat!("italy").first }
  let(:france_phone) { open_session.tap { |session| session.get "/games/#{id}/seat-link", params: { token: france_and_token.last } } }

  # Minutes after noon, so a row's time says on which side of a reveal it was made.
  def at(minute, &) = travel_to(Time.utc(2027, 1, 5, 12, minute), &)

  def hold(power, province) = json_of(rules_order(:hold, power, province))

  def owner(center) = { "action" => "owner_set", "center" => center, "to" => "germany" }

  def reveal!(minute)
    at(minute) do
      france.save_orders!(game.open_phase, { "par" => hold(:france, :par) }, submit: true)
      game.open_phase.reveal!
    end
  end

  def reopen!(minute, number = 1) = at(minute) { game.reopen_latest!(number) }

  def retire! = at(55) { game.retire! }

  def history(session)
    session.get "/games/#{id}/history"
    expect(session.response).to have_http_status(:ok)
    Nokogiri::HTML5(session.response.body)
  end

  def rows(session, block = "[data-reopened-block]") = history(session).css("#{block} [data-event-log] > li").map { |row| row.text.squish }

  def flag_row(session, block = "[data-reopened-block]") = rows(session, block).find { |row| row.include?("doesn't match the table") }

  def stranger?(session) = session.response.status == 404 && session.response.body.include?("We can't find that page.")

  def events(minute, seat:, center:)
    at(minute) do
      game.step_in!(game.open_phase, "france", unheld: false)
      game.reissue_seat!(italy)
      game.edit_position!(1, owner(center))
      game.flag_board!(seat, 1, "Belgium")
    end
  end

  describe "the record a seat reads" do
    before do
      events(0, seat: france, center: "bel")
      reveal!(10)
      reopen!(20)
      events(30, seat: england, center: "hol")
    end

    it "holds what was made before the replaced reveal, and the reopening, and nothing made after it" do
      retire!
      page = history(france_phone)
      block = page.at_css("[data-reopened-block]")

      expect(block.at_css("h2").text).to eq("Spring 1901 · Movement")
      expect(rows(france_phone).size).to eq(5)
      expect(rows(france_phone).grep(/12:30/)).to be_empty
      expect(rows(france_phone).grep(/reopened/).size).to eq(1)
      expect(rows(france_phone).join(" ")).to include("stepped in for France", "Italy", "doesn't match the table").and include("12:00 PM UTC")
      expect(block.css("a").map { |a| a["href"] }).to eq([ "/games/#{id}/phases/1/replaced/1" ])
      expect(page.at_css("[data-removed]")).to be_nil
      expect(page.text).not_to include("No phase has been revealed yet.")
    end

    it "answers its replaced results to the seat and the host" do
      retire!

      [ france_phone, host ].each do |session|
        session.get "/games/#{id}/phases/1/replaced/1"
        expect(session.response).to have_http_status(:ok)
        page = Nokogiri::HTML5(session.response.body)
        expect(page.at_css("[data-results]").text).to include("PAR")
        expect(page.css("[data-game-over], turbo-cable-stream-source")).to be_empty
      end
    end

    it "leaves the host's block as it was, with the replaced results linked" do
      before = rows(host, "[data-open-block]")
      retire!

      expect(rows(host, "[data-open-block]").map { |row| row.sub(/ ?Results it replaced\z/, "") }).to eq(before)
      expect(before.size).to eq(9)
      expect(history(host).css("[data-open-block] a").map { |a| a["href"] }).to include("/games/#{id}/phases/1/replaced/1")
      expect(history(host).at_css("[data-reopened-block]")).to be_nil
    end

    it "shows a seat nothing of the reopened phase while the game goes on" do
      page = history(france_phone)

      expect(page.at_css("[data-reopened-block]")).to be_nil
      expect(page.text).not_to include("reopened", "stepped in")
      france_phone.get "/games/#{id}/phases/1/replaced/1"
      expect(stranger?(france_phone)).to be(true)
    end

    it "gives a stranger the stranger response" do
      retire!
      stranger = open_session

      [ "/games/#{id}/history", "/games/#{id}/phases/1/replaced/1" ].each do |path|
        stranger.get path
        expect(stranger?(stranger)).to be(true), path
      end
    end
  end

  describe "a board flag raised before the replaced reveal" do
    before do
      at(0) { game.flag_board!(france, 1, "Belgium") }
    end

    let(:flag) { BoardFlag.sole }
    let(:still_open) { "France said the board doesn't match the table at 12:00 PM UTC; it was still open when the phase was revealed." }

    it "reads to a seat as still open when the host dismissed it after the reopening, and the host reads the dismissal" do
      reveal!(10)
      reopen!(20)
      at(30) { game.dismiss_board_flag!(1, flag.id) }
      retire!

      expect(flag_row(france_phone)).to end_with(still_open)
      expect(flag_row(host, "[data-open-block]")).to include("left the board as it is at 12:30 PM UTC")
    end

    it "reads to a seat as still open when an edit ended it after the reopening" do
      reveal!(10)
      reopen!(20)
      at(30) { game.edit_position!(1, { "action" => "unit_removed", "province" => "par" }) } # an edit ends the flags of the powers it touches
      retire!

      expect(flag_row(france_phone)).to end_with(still_open)
      expect(flag_row(host, "[data-open-block]")).to include("the host changed the board at 12:30 PM UTC")
    end

    it "reads as still open when nothing ever ended it" do
      reveal!(10)
      reopen!(20)
      retire!

      expect(flag_row(france_phone)).to end_with(still_open)
    end

    it "keeps its ending when it ended before the reveal" do
      at(5) { game.dismiss_board_flag!(1, flag.id) }
      reveal!(10)
      reopen!(20)
      retire!

      expect(flag_row(france_phone)).to include("left the board as it is at 12:05 PM UTC")
    end
  end

  it "takes the latest replaced reveal after two reopenings, and answers both replaced results" do
    reveal!(10)
    reopen!(20)
    at(25) { game.flag_board!(france, 1, "Belgium") }
    reveal!(30)
    reopen!(40)
    at(50) { game.step_in!(game.open_phase, "france", unheld: false) }
    retire!

    expect(rows(france_phone).grep(/reopened/).size).to eq(2)
    expect(rows(france_phone).grep(/12:25/).size).to eq(1)
    expect(rows(france_phone).join(" ")).not_to include("stepped in")
    [ 1, 2 ].each do |number|
      [ france_phone, host ].each do |session|
        session.get "/games/#{id}/phases/1/replaced/#{number}"
        expect(session.response).to have_http_status(:ok), number.to_s
      end
    end
  end

  it "shows a withdrawn draw's row, and nothing a removed phase held" do
    reveal!(10)
    at(12) { game.step_in!(game.open_phase, "france", unheld: false) } # in the phase the draw removes
    at(15) { game.declare_draw!(1) }
    reopen!(20)
    retire!

    expect(rows(france_phone).map { |row| row[/\AThe host \w+/] }).to eq([ "The host declared", "The host reopened" ])
    expect(history(france_phone).at_css("[data-removed]")).to be_nil
  end

  it "keeps a phase never reopened without replaced results" do
    reveal!(10)
    retire!

    expect(history(france_phone).at_css("[data-reopened-block]")).to be_nil
    france_phone.get "/games/#{id}/phases/2/replaced/1"
    expect(stranger?(france_phone)).to be(true)
  end
end
