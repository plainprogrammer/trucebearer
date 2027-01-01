require "rails_helper"
require_relative "../support/rules_helpers"

# A power nobody holds reads "Not joined" in the first turn and "Absent" after it, with its glyph before the word; a held seat
# that has not submitted stays "Not submitted"; a power with nothing to order stays "Nothing to do".
RSpec.describe "A power nobody holds in the status list", type: :request do
  include RulesHelpers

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

  [ [ "/games/%<id>s", "Not joined", 1 ], [ "/games/%<id>s/host", "Not joined", 1 ],
    [ "/games/%<id>s", "Absent", 2 ], [ "/games/%<id>s/host", "Absent", 2 ] ].each do |template, word, turn|
    it "says #{word} with the glyph directly before the word for an unheld power, and Not submitted for a held one, on #{template.sub('%<id>s', ':id')} in turn #{turn}" do
      game.open_phase.reveal! if turn > 1
      game.take_seat!("france")
      rows = rows_of(format(template, id: id))

      absent = rows.fetch("turkey").at_css(".seat-status__state.seat-status__absent")
      expect(absent.text).to eq(word)
      expect(absent.children.map(&:name)).to eq([ "svg", "text" ])
      expect(absent.at_css("svg.glyph--absent")).to be_present
      expect(state(rows.fetch("france")).text).to eq("Not submitted")
      expect(state(rows.fetch("france"))["class"]).to eq("seat-status__state")
      expect(state(rows.fetch("england")).text).to eq("Not submitted")
      expect(rows.values.map { |row| state(row).text }.tally).to eq(word => 5, "Not submitted" => 2)
    end
  end

  it "gives the absent state no class on any other row" do
    rows = rows_of("/games/#{id}")

    expect(rows.select { |_, row| state(row)["class"].include?("seat-status__absent") }.keys).to eq(%w[austria france germany italy russia turkey])
  end

  it "says Nothing to do, with no glyph, for an unheld power with nothing to order in a retreat phase" do
    phase.update_columns(position: rules_position(units: [ [ :germany, :army, :yor ] ], phase: "retreat", dislodged: [ [ :france, :army, :lon, :yor ] ]))
    rows = rows_of("/games/#{id}")

    expect(state(rows.fetch("turkey")).text).to eq("Nothing to do")
    expect(state(rows.fetch("turkey")).element_children).to be_empty
    expect(state(rows.fetch("turkey"))["class"]).to eq("seat-status__state")
    expect(state(rows.fetch("france")).text).to eq("Not joined") # it has a dislodged unit to order and nobody holds it
  end

  it "says Nothing to do, with no glyph, for an unheld power with nothing to order in an adjustment phase" do
    phase.update_columns(position: rules_position(units: [ [ :england, :army, :yor ] ], ownership: { lon: :england, edi: :england }, phase: "adjustment", season: "fall"))
    rows = rows_of("/games/#{id}")

    expect(state(rows.fetch("turkey")).text).to eq("Nothing to do")
    expect(rows.values.map { |row| state(row).text }.tally).to eq("Nothing to do" => 6, "Not submitted" => 1)
    expect(rows.values.map { |row| state(row)["class"] }.uniq).to eq([ "seat-status__state" ])
  end

  it "says Nothing to do for an unheld power in a movement phase that has no units" do
    phase.update_columns(position: rules_position(units: [ [ :england, :army, :lon ] ]))
    rows = rows_of("/games/#{id}")

    expect(state(rows.fetch("turkey")).text).to eq("Nothing to do")
    expect(state(rows.fetch("england")).text).to eq("Not submitted")
  end

  it "says Submitted for an unheld seat whose orders the host entered and submitted" do
    seat = game.seats.create!(power: "turkey")
    seat.save_orders!(phase, {}, submit: true)
    rows = rows_of("/games/#{id}")

    expect(state(rows.fetch("turkey")).text).to eq("Submitted")
    expect(state(rows.fetch("turkey"))["class"]).to eq("seat-status__state")
    expect(state(rows.fetch("turkey")).at_css("svg.glyph--submitted")).to be_present
  end

  it "reads Not submitted in the same request after a player takes an unheld power's seat" do
    expect(state(rows_of("/games/#{id}").fetch("france")).text).to eq("Not joined")

    game.take_seat!("france")

    expect(state(rows_of("/games/#{id}").fetch("france")).text).to eq("Not submitted")
  end

  it "sends one snapshot after a join, and the join still succeeds when the cable call fails" do
    stream = "seat_status:#{id}"
    before = ActionCable.server.pubsub.broadcasts(stream).size
    game.take_seat!("france")
    payloads = ActionCable.server.pubsub.broadcasts(stream).map { |raw| JSON.parse(raw) }

    expect(payloads.size).to eq(before + 1)
    france = Nokogiri::HTML5.fragment(payloads.last).at_css("[data-power='france'] .seat-status__state")
    expect(france.text).to eq("Not submitted")
    expect(Nokogiri::HTML5.fragment(payloads.last).at_css("[data-power='turkey'] .seat-status__state").text).to eq("Not joined")

    allow(Turbo::StreamsChannel).to receive(:broadcast_stream_to).and_raise("down")
    expect { game.take_seat!("italy") }.not_to raise_error
  end

  it "keeps the state of a power a function of who holds it and whether it submitted, not of any order" do
    england = game.seats.find_by(power: "england")
    plain = rows_of("/games/#{id}").transform_values { |row| state(row).to_html }
    england.save_orders!(phase, { "lon" => json_of(rules_order(:hold, :england, :lon)) })

    expect(rows_of("/games/#{id}").transform_values { |row| state(row).to_html }).to eq(plain)
  end
end
