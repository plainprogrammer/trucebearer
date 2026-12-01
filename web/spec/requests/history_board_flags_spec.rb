require "rails_helper"
require_relative "../support/rules_helpers"

# Spec 050 D4 (the merge point) with spec 049 D11: a board flag is a row of the history, as a power, a time and how it ended, and never the
# note. A flag of a removed phase is a line of the host-only removed lines.
RSpec.describe "Board flags in the game history", type: :request do
  include RulesHelpers
  include ActiveSupport::Testing::TimeHelpers

  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:host) { created.session }
  let!(:france_and_token) { game.take_seat!("france") }
  let(:france) { france_and_token.first }
  let!(:germany_and_token) { game.take_seat!("germany") }
  let(:germany) { germany_and_token.first }
  let(:germany_phone) { open_session.tap { |phone| phone.get "/games/#{id}/seat-link", params: { token: germany_and_token.last } } }
  let(:instant) { Time.utc(2026, 12, 1, 12, 0, 0) }
  let(:add_unit) { { "action" => "unit_added", "power" => "france", "type" => "army", "province" => "bur", "coast" => nil } }

  def page(session = host) = Nokogiri::HTML5(session.response.body)
  def phase(number) = game.phases.find_by(number: number)

  def history(session)
    session.get "/games/#{id}/history"
    expect(session.response).to have_http_status(:ok)
    page(session)
  end

  def log_texts(node) = node.css("[data-event-log] > li").map { |row| reading_text(row) }
  def removed_texts(node) = node.css("[data-removed] li").map { |line| reading_text(line) }

  describe "a flag in a revealed phase" do
    before do
      travel_to(instant) { game.flag_board!(france, 1, "never shown: Paris is not mine") }
      travel_to(instant + 1.minute) { game.edit_position!(1, add_unit) }
      travel_to(instant + 2.minute) { game.flag_board!(germany, 1, "nor this") }
      travel_to(instant + 3.minute) { game.dismiss_board_flag!(1, BoardFlag.find_by(seat_id: germany.id).id) }
      travel_to(instant + 4.minute) { game.flag_board!(england_seat, 1, nil) }
      travel_to(instant + 5.minute) { phase(1).reveal! }
    end

    let(:england_seat) { game.host_seat }

    it "lists, for a seat and for the host, each flag with its power, its time and how it ended, in the order it happened, and no note" do
      [ germany_phone, host ].each do |viewer|
        doc = history(viewer)
        rows = log_texts(doc.at_css("[data-timeline]"))

        expect(rows.size).to eq(4)
        expect(rows[0]).to eq("France said the board doesn't match the table at 12:00 PM UTC; the host changed the board at 12:01 PM UTC.")
        expect(rows[2]).to eq("Germany said the board doesn't match the table at 12:02 PM UTC; the host looked at it and left the board as it is at 12:03 PM UTC.")
        expect(rows[3]).to eq("England said the board doesn't match the table at 12:04 PM UTC; it was still open when the phase was revealed.")
        expect(rows[1]).to start_with("The host changed the board:")
        expect(viewer.response.body).not_to match(/never shown|nor this|Paris is not mine/)
        expect(doc.css("[data-timeline] .power-badge").map { |badge| badge.text }).to include("France", "Germany", "England")
      end
    end
  end

  describe "a flag and the edit that ends it at one instant" do
    it "reads the flag first, then the board change" do
      travel_to(instant) do
        game.flag_board!(france, 1, nil)
        game.edit_position!(1, add_unit)
        phase(1).reveal!
      end

      rows = log_texts(history(host).at_css("[data-timeline]"))

      expect(rows.first).to start_with("France said the board doesn't match the table at 12:00 PM UTC; the host changed the board at 12:00 PM UTC.")
      expect(rows.second).to start_with("The host changed the board:")
    end
  end

  describe "a flag raised in the open phase" do
    before do
      travel_to(instant) { phase(1).reveal! }
      travel_to(instant + 1.minute) { game.flag_board!(france, 2, "private words") }
    end

    it "is in the host's open-phase block only, and never in a seat's history" do
      doc = history(host)
      expect(log_texts(doc.at_css("[data-open-block]"))).to eq([ "France said the board doesn't match the table at 12:01 PM UTC." ])
      expect(host.response.body).not_to include("private words")

      seat_doc = history(germany_phone)
      expect(seat_doc.at_css("[data-open-block]")).to be_nil
      expect(seat_doc.css("[data-event-log]")).to be_empty
      expect(germany_phone.response.body).not_to match(/doesn't match the table|private words/)
    end

    it "reads as ended by an edit once the host changed the board, still in the open block" do
      travel_to(instant + 2.minute) { game.edit_position!(2, add_unit) }

      rows = log_texts(history(host).at_css("[data-open-block]"))

      expect(rows.first).to eq("France said the board doesn't match the table at 12:01 PM UTC; the host changed the board at 12:02 PM UTC.")
    end
  end

  describe "the drift flags of a removed phase" do
    before do
      travel_to(instant) { phase(1).reveal! }
      travel_to(instant + 1.minute) { game.flag_board!(france, 2, "secret note") }
      travel_to(instant + 2.minute) { game.flag_board!(germany, 2, nil) }
      travel_to(instant + 3.minute) { game.dismiss_board_flag!(2, BoardFlag.find_by(seat_id: germany.id).id) }
    end

    it "gives the host a line for each under a reopening, and a seat nothing of them" do
      travel_to(instant + 4.minute) { game.reopen_latest!(1) }

      block = history(host).at_css("[data-open-block]")
      expect(log_texts(block).first).to start_with("The host reopened Spring 1901 · Movement at 12:04 PM UTC")
      expect(removed_texts(block)).to eq([ "France said the board doesn't match the table at 12:01 PM UTC.", "Germany said the board doesn't match the table at 12:02 PM UTC." ])
      expect(host.response.body).not_to include("secret note")

      travel_to(instant + 5.minute) { phase(1).reveal! }
      seat_doc = history(germany_phone)
      expect(removed_texts(seat_doc)).to be_empty
      expect(germany_phone.response.body).not_to match(/doesn't match the table|secret note/)
    end

    it "gives the host the same lines under a draw" do
      travel_to(instant + 4.minute) { game.declare_draw!(1) }

      doc = history(host)

      expect(removed_texts(doc.at_css("[data-standing-draw]"))).to eq([ "France said the board doesn't match the table at 12:01 PM UTC.", "Germany said the board doesn't match the table at 12:02 PM UTC." ])
      expect(history(germany_phone).css("[data-removed]")).to be_empty
      expect(germany_phone.response.body).not_to match(/doesn't match the table|secret note/)
    end
  end
end
