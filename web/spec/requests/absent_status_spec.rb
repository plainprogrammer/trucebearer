require "rails_helper"
require_relative "../support/rules_helpers"

# Spec 048 Story 1, D3: a power nobody holds reads "Absent" in the status list, with its glyph before the word; a held seat that has not
# submitted stays "Not submitted"; a power with nothing to order stays "Nothing to do".
RSpec.describe "Absent in the status list", type: :request do
  include RulesHelpers

  around { |example| with_passphrase { example.run } }

  let!(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:phase) { game.current_phase }
  let(:phone) { created.session }

  def rows_of(path)
    phone.get path
    Nokogiri::HTML5(phone.response.body).css("#seat-status .seat-status__row").to_h { |row| [ row["data-power"], row ] }
  end

  def state(row) = row.at_css(".seat-status__state")

  [ "/games/%<id>s", "/games/%<id>s/host" ].each do |template|
    it "says Absent with the glyph directly before the word for an unheld power, and Not submitted for a held one, on #{template.sub('%<id>s', ':id')} (AC-1.1)" do
      game.take_seat!("france")
      rows = rows_of(format(template, id: id))

      absent = rows.fetch("turkey").at_css(".seat-status__state.seat-status__absent")
      expect(absent.text).to eq("Absent")
      expect(absent.children.map(&:name)).to eq([ "svg", "text" ])
      expect(absent.at_css("svg.glyph--absent")).to be_present
      expect(state(rows.fetch("france")).text).to eq("Not submitted")
      expect(state(rows.fetch("france"))["class"]).to eq("seat-status__state")
      expect(state(rows.fetch("england")).text).to eq("Not submitted")
      expect(rows.values.map { |row| state(row).text }.tally).to eq("Absent" => 5, "Not submitted" => 2)
    end
  end

  it "gives the absent state no class on any other row (AC-1.1)" do
    rows = rows_of("/games/#{id}")

    expect(rows.select { |_, row| state(row)["class"].include?("seat-status__absent") }.keys).to eq(%w[austria france germany italy russia turkey])
  end

  it "says Nothing to do, with no glyph, for an unheld power with nothing to order in a retreat phase (AC-1.2)" do
    phase.update_columns(position: rules_position(units: [ [ :germany, :army, :yor ] ], phase: "retreat", dislodged: [ [ :france, :army, :lon, :yor ] ]))
    rows = rows_of("/games/#{id}")

    expect(state(rows.fetch("turkey")).text).to eq("Nothing to do")
    expect(state(rows.fetch("turkey")).element_children).to be_empty
    expect(state(rows.fetch("turkey"))["class"]).to eq("seat-status__state")
    expect(state(rows.fetch("france")).text).to eq("Absent") # it has a dislodged unit to order and nobody holds it
  end

  it "says Nothing to do, with no glyph, for an unheld power with nothing to order in an adjustment phase (AC-1.2)" do
    phase.update_columns(position: rules_position(units: [ [ :england, :army, :yor ] ], ownership: { lon: :england, edi: :england }, phase: "adjustment", season: "fall"))
    rows = rows_of("/games/#{id}")

    expect(state(rows.fetch("turkey")).text).to eq("Nothing to do")
    expect(rows.values.map { |row| state(row).text }.tally).to eq("Nothing to do" => 6, "Not submitted" => 1)
    expect(rows.values.map { |row| state(row)["class"] }.uniq).to eq([ "seat-status__state" ])
  end

  it "says Absent for an unheld power in a movement phase that has no units (AC-1.3)" do
    phase.update_columns(position: rules_position(units: [ [ :england, :army, :lon ] ]))
    rows = rows_of("/games/#{id}")

    expect(state(rows.fetch("turkey")).text).to eq("Absent")
    expect(state(rows.fetch("england")).text).to eq("Not submitted")
  end

  it "says Submitted for an unheld seat whose orders the host entered and submitted (AC-1.4)" do
    seat = game.seats.create!(power: "turkey")
    seat.save_orders!(phase, {}, submit: true)
    rows = rows_of("/games/#{id}")

    expect(state(rows.fetch("turkey")).text).to eq("Submitted")
    expect(state(rows.fetch("turkey"))["class"]).to eq("seat-status__state")
    expect(state(rows.fetch("turkey")).at_css("svg.glyph--submitted")).to be_present
  end

  it "reads Not submitted in the same request after a player takes an unheld power's seat (AC-1.5)" do
    expect(state(rows_of("/games/#{id}").fetch("france")).text).to eq("Absent")

    game.take_seat!("france")

    expect(state(rows_of("/games/#{id}").fetch("france")).text).to eq("Not submitted")
  end

  it "sends one snapshot after a join, and the join still succeeds when the cable call fails (AC-1.5)" do
    stream = "seat_status:#{id}"
    before = ActionCable.server.pubsub.broadcasts(stream).size
    game.take_seat!("france")
    payloads = ActionCable.server.pubsub.broadcasts(stream).map { |raw| JSON.parse(raw) }

    expect(payloads.size).to eq(before + 1)
    france = Nokogiri::HTML5.fragment(payloads.last).at_css("[data-power='france'] .seat-status__state")
    expect(france.text).to eq("Not submitted")
    expect(Nokogiri::HTML5.fragment(payloads.last).at_css("[data-power='turkey'] .seat-status__state").text).to eq("Absent")

    allow(Turbo::StreamsChannel).to receive(:broadcast_stream_to).and_raise("down")
    expect { game.take_seat!("italy") }.not_to raise_error
  end

  it "keeps the state of a power a function of who holds it and whether it submitted, not of any order (D4)" do
    england = game.seats.find_by(power: "england")
    plain = rows_of("/games/#{id}").transform_values { |row| state(row).to_html }
    england.save_orders!(phase, { "lon" => json_of(rules_order(:hold, :england, :lon)) })

    expect(rows_of("/games/#{id}").transform_values { |row| state(row).to_html }).to eq(plain)
  end
end
