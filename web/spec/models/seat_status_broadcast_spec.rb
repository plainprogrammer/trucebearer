require "rails_helper"
require_relative "../support/rules_helpers"
require_relative "../support/results_fixtures"

# When the status stream is told, what it is told, and what a failure does.
RSpec.describe "Seat status broadcast" do
  include RulesHelpers
  include ResultsFixtures

  let(:game) { Game.start!(host: host_account, power: "england").game }
  let(:seat) { game.seats.find_by(power: "england") }
  let(:phase) { game.current_phase }
  let(:stream) { "seat_status:#{game.public_id}" }

  # What Action Cable's test adapter kept for a stream, JSON-decoded (it stores the string JSON-encoded).
  def payloads = ActionCable.server.pubsub.broadcasts(stream).map { |raw| JSON.parse(raw) }

  def state_of(payload, power) = Nokogiri::HTML5.fragment(payload).at_css("[data-power='#{power}'] .seat-status__state").text

  def hold_lon = { "lon" => JSON.generate({ "format" => 1, "type" => "hold", "power" => "england", "at" => "lon" }) }

  it "sends one broadcast to the game's status stream when England submits, and England's row says Submitted" do
    seat.save_orders!(phase, {}, submit: true)

    expect(payloads.size).to eq(1)
    row = Nokogiri::HTML5.fragment(payloads.first).at_css("[data-power='england']")
    expect(row[:class]).to include("seat-status__row")
    expect(row.at_css(".seat-status__state").text).to eq("Submitted")
  end

  it "sends no status broadcast for the reveal that ends the game, and has no message to send afterwards" do
    owned = RulesEngine.supply_centers.first(RulesEngine.victory_centers).to_h { |center| [ center.to_sym, :germany ] }
    reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: owned)

    expect(game.over?).to be(true)
    expect(payloads).to be_empty
    expect(game.seat_status_message).to be_nil
  end

  it "sends nothing for a save that does not submit" do
    seat.save_orders!(phase, hold_lon)

    expect(payloads).to be_empty
  end

  it "sends one broadcast when a submitted seat changes an order, and England's row then says Not submitted" do
    seat.save_orders!(phase, {}, submit: true)
    seat.save_orders!(phase, hold_lon)

    expect(payloads.size).to eq(2)
    expect(state_of(payloads.last, "england")).to eq("Not submitted")
  end

  it "sends nothing when an edit and a re-submit end where they began" do
    seat.save_orders!(phase, {}, submit: true)
    seat.save_orders!(phase, hold_lon, submit: true)

    expect(payloads.size).to eq(1)
  end

  it "sends nothing when the save is refused, stale or on a revealed phase" do
    expect { seat.save_orders!(phase, { "par" => "{}" }, submit: true) }.to raise_error(Seat::Refusal)
    stale = Seat.find(seat.id) # a second copy of the seat, loaded before the host reissues it
    game.reissue_seat!(seat) # a seat that had not submitted: no message, and the copy's digest is now stale
    expect { stale.save_orders!(phase, {}, submit: true) }.to raise_error(Seat::Stale)
    expect(payloads).to be_empty

    revealed = game.current_phase
    revealed.reveal!
    ActionCable.server.pubsub.clear_messages(stream) # the reveal's own message is not under test here
    expect { game.seats.find_by(power: "england").save_orders!(revealed, {}, submit: true) }.to raise_error(Phase::Revealed)
    expect(payloads).to be_empty
  end

  it "keeps the save, and its answer, when the cable call raises, and logs only the exception's class" do
    allow(Turbo::StreamsChannel).to receive(:broadcast_stream_to).and_raise(IOError, "secret detail")
    allow(Rails.logger).to receive(:warn)

    expect(seat.save_orders!(phase, {}, submit: true)).to eq(Seat::Saved.new(changed: false, submitted: true))
    expect(seat.submitted?(phase)).to be(true)
    expect(Rails.logger).to have_received(:warn).with("seat status broadcast failed: IOError")
  end

  it "builds the message the broadcast sends from one method that a catch-up shares" do
    seat.save_orders!(phase, {}, submit: true)

    expect(game.seat_status_message).to eq(payloads.last)
  end

  it "generates public ids in the shape the channels parse" do
    expect(game.public_id).to match(/\A#{Game::PUBLIC_ID_PATTERN}\z/)
  end

  it "does not hide a template that raises" do
    allow(ApplicationController).to receive(:render).and_raise(RuntimeError, "boom")

    expect { seat.save_orders!(phase, {}, submit: true) }.to raise_error(RuntimeError, "boom")
  end

  it "sends one broadcast when the host reissues a submitted seat, and none for a seat that had not submitted" do
    seat.save_orders!(phase, {}, submit: true)
    game.reissue_seat!(seat)
    expect(payloads.size).to eq(2)
    expect(state_of(payloads.last, "england")).to eq("Not submitted")

    france = game.take_seat!("france").first
    expect(payloads.size).to eq(3) # the join sends one
    game.reissue_seat!(france)
    expect(payloads.size).to eq(3)
  end

  it "sends one broadcast at a reveal, England Not submitted and the six powers nobody holds Absent, and none for a reveal that finds the phase done" do
    seat.save_orders!(phase, {}, submit: true)
    expect(phase.reveal!.status).to eq(:revealed)

    expect(payloads.size).to eq(2)
    states = Nokogiri::HTML5.fragment(payloads.last).css(".seat-status__state").map(&:text)
    expect(states).to eq([ "Absent", "Not submitted" ] + [ "Absent" ] * 5)
    expect(Phase.find(phase.id).reveal!.status).to eq(:already)
    expect(payloads.size).to eq(2)
  end

  it "sends Not joined again when the first reveal is taken back" do
    phase.reveal!
    expect(state_of(payloads.last, "turkey")).to eq("Absent")

    game.reopen_latest!(1)

    expect(state_of(payloads.last, "turkey")).to eq("Not joined")
  end

  [ false, true ].each do |submitted|
    it "turns a stepped-in power from #{submitted ? 'Submitted' : 'Not joined'} to Not submitted when the host reissues its seat" do
      game.step_in!(phase, "turkey", unheld: true)
      turkey = game.seats.find_by!(power: "turkey")
      turkey.save_orders!(phase, {}, submit: true) if submitted
      expect(state_of(Game.find(game.id).seat_status_message, "turkey")).to eq(submitted ? "Submitted" : "Not joined") # a fresh record, so this caches no seat
      sent = payloads.size

      game.reissue_seat!(turkey)

      expect(payloads.size).to eq(sent + 1)
      expect(state_of(payloads.last, "turkey")).to eq("Not submitted")
    end
  end

  # In an adjustment phase an owner edit changes who has a build due, so the list is told, with nobody submitted.
  it "sends one broadcast after any edit of an adjustment phase, naming each seat's state from the new position" do
    phase.update_columns(position: rules_position(units: [ [ :england, :army, :lon ] ], ownership: { lon: :england }, phase: "adjustment", season: "fall"))
    expect(phase.reload.seat_statuses.map(&:idle).uniq).to eq([ true ])

    game.edit_position!(1, { "action" => "owner_set", "center" => "edi", "to" => "england" })

    expect(payloads.size).to eq(1)
    states = Nokogiri::HTML5.fragment(payloads.last).css(".seat-status__state").map(&:text)
    expect(states.first(1)).to eq([ "Nothing to do" ]) # Austria: nothing due, and no order or submission read
    expect(states.tally).to eq("Nothing to do" => 6, "Not submitted" => 1)
    expect(Nokogiri::HTML5.fragment(payloads.last).at_css("[data-power='england'] .seat-status__state").text).to eq("Not submitted")
  end

  it "sends one broadcast after an edit of a retreat phase, and none after an edit of a movement phase that withdrew nothing" do
    game.edit_position!(1, { "action" => "owner_set", "center" => "bel", "to" => "france" })
    expect(payloads).to be_empty

    phase.update_columns(position: rules_position(units: [ [ :germany, :army, :yor ] ], phase: "retreat", dislodged: [ [ :england, :army, :lon, :yor ] ]))
    game.edit_position!(1, { "action" => "owner_set", "center" => "bel", "to" => "germany" })
    expect(payloads.size).to eq(1)
  end
end
