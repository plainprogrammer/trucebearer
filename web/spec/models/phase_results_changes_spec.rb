require "rails_helper"
require_relative "../support/rules_helpers"

# Spec 047 D11, Story 6 (AC-6.1 to AC-6.5): what a phase revealed again says about its results, compared with the results the reopening replaced.
# PhaseResults reads the two results' hash forms and nothing else.
RSpec.describe PhaseResults, "after a reopening" do
  include RulesHelpers

  let(:game) { Game.start!(host: host_account, power: "england").game }
  let(:england) { game.seats.find_by(power: "england") }
  let!(:france) { game.take_seat!("france").first }
  let(:phase) { game.phases.find_by(number: 1) }

  def hold(power, at) = json_of(rules_order(:hold, power, at))

  def results_for(phase) = described_class.new(phase.reload)

  def reveal_reopen_reveal!(first:, second:, seat: england)
    seat.save_orders!(phase, first, submit: true)
    phase.reveal!
    game.reopen_latest!(1)
    seat.save_orders!(phase.reload, second, submit: true)
    phase.reload.reveal!
    results_for(phase)
  end

  def changed_rows(results) = results.groups.flat_map(&:rows).select(&:changed).map { |row| [ row.power, row.province ] }

  it "marks exactly the rows whose outcome differs and counts them (AC-6.1)" do
    france.save_orders!(phase, { "par" => hold(:france, :par) }, submit: true)
    results = reveal_reopen_reveal!(first: { "lon" => json_of(move(:england, :lon, :nth)) }, second: { "lon" => hold(:england, :lon) })

    expect(results).to be_reopened
    expect(changed_rows(results)).to eq([ [ "england", "lon" ] ])
    expect(results.changed_count).to eq(1)
    expect(results.taken_out_count).to eq(0)
  end

  it "reports nothing changed when every outcome is the same (AC-6.2)" do
    results = reveal_reopen_reveal!(first: { "lon" => hold(:england, :lon) }, second: { "lon" => hold(:england, :lon) })

    expect(results).to be_reopened
    expect([ results.changed_count, results.taken_out_count, changed_rows(results) ]).to eq([ 0, 0, [] ])
  end

  it "is not reopened, and marks nothing, for a phase that never was (AC-6.3)" do
    england.save_orders!(phase, { "lon" => hold(:england, :lon) }, submit: true)
    phase.reveal!
    results = results_for(phase)

    expect(results).not_to be_reopened
    expect(changed_rows(results)).to be_empty
  end

  it "compares with the results the latest reopening replaced (AC-6.3)" do
    england.save_orders!(phase, { "lon" => json_of(move(:england, :lon, :nth)) }, submit: true)
    phase.reveal!
    game.reopen_latest!(1)
    england.save_orders!(phase.reload, { "lon" => hold(:england, :lon) }, submit: true)
    phase.reload.reveal!
    game.reopen_latest!(1)
    phase.reload.reveal! # unchanged orders: the same results the second reopening replaced, though the first reopening replaced a move

    results = results_for(phase)
    expect(phase.reopenings.count).to eq(2)
    expect([ results.changed_count, changed_rows(results) ]).to eq([ 0, [] ])
  end

  it "counts a withdrawn build as an order taken out, not as changed (AC-6.1a)" do
    game2 = Game.start!(host: host_account, power: "germany").game
    germany = game2.seats.find_by(power: "germany")
    adjustment = game2.phases.find_by(number: 1)
    adjustment.update_columns(position: RulesEngine.load_position(
      "format" => 1, "map" => "classic", "season" => "fall", "year" => 1901, "phase" => "adjustment",
      "units" => [ { "power" => "germany", "type" => "army", "location" => { "province" => "pru", "coast" => nil } } ],
      "ownership" => { "kie" => "germany", "mun" => "germany", "ber" => "germany" }, "standoffs" => [], "dislodged_units" => []
    ))
    build = JSON.generate(RulesEngine.load_order("format" => 1, "type" => "build", "power" => "germany", "at" => "kie", "unit_type" => "army", "coast" => nil).to_h)
    germany.save_orders!(adjustment.reload, { "kie" => build }, submit: true)
    adjustment.reload.reveal!
    game2.reopen_latest!(1)
    germany.save_orders!(adjustment.reload, { "kie" => "" }, submit: true)
    adjustment.reload.reveal!

    results = described_class.new(adjustment.reload)
    expect(results.taken_out_count).to eq(1)
    expect(results.changed_count).to eq(0)
  end

  def adjustment_game
    game2 = Game.start!(host: host_account, power: "germany").game
    germany = game2.seats.find_by(power: "germany")
    first = game2.phases.find_by(number: 1)
    first.update_columns(position: RulesEngine.load_position(
      "format" => 1, "map" => "classic", "season" => "fall", "year" => 1901, "phase" => "adjustment",
      "units" => [ { "power" => "germany", "type" => "army", "location" => { "province" => "pru", "coast" => nil } } ],
      "ownership" => { "kie" => "germany", "mun" => "germany", "ber" => "germany" }, "standoffs" => [], "dislodged_units" => []
    ))
    [ game2, germany, first.reload ]
  end

  def build_text(at) = JSON.generate(RulesEngine.load_order("format" => 1, "type" => "build", "power" => "germany", "at" => at, "unit_type" => "army", "coast" => nil).to_h)

  it "marks a changed build and leaves an equal one unmarked, with the build that moved counted as taken out (AC-6.4)" do
    game2, germany, adjustment = adjustment_game
    germany.save_orders!(adjustment, { "kie" => build_text("kie"), "mun" => build_text("mun") }, submit: true)
    adjustment.reload.reveal!
    game2.reopen_latest!(1)
    germany.save_orders!(adjustment.reload, { "mun" => "", "ber" => build_text("ber") }, submit: true)
    adjustment.reload.reveal!

    results = described_class.new(adjustment.reload)
    expect(changed_rows(results)).to eq([ [ "germany", "ber" ] ]) # kie is an equal build and stays unmarked
    expect(results.groups.flat_map(&:rows).map(&:province)).to include("kie", "ber")
    expect(results.taken_out_count).to eq(1) # the build in mun has no outcome now
  end

  it "marks a retreat given up as a changed row, because the gem gives that unit an implied disband, and reports nothing taken out (AC-6.1a, AC-6.4)" do
    game2 = Game.start!(host: host_account, power: "germany").game
    germany = game2.seats.find_by(power: "germany")
    retreat = game2.phases.find_by(number: 1)
    retreat.update_columns(position: RulesEngine.load_position(
      "format" => 1, "map" => "classic", "season" => "spring", "year" => 1901, "phase" => "retreat",
      "units" => [ { "power" => "austria", "type" => "army", "location" => { "province" => "vie", "coast" => nil } },
                   { "power" => "germany", "type" => "army", "location" => { "province" => "mun", "coast" => nil } } ],
      "ownership" => {}, "standoffs" => [],
      "dislodged_units" => [ { "unit" => { "power" => "germany", "type" => "army", "location" => { "province" => "bur", "coast" => nil } }, "attacker_from" => "par", "by_convoy" => false } ]
    ))
    move_text = JSON.generate(RulesEngine.load_order("format" => 1, "type" => "retreat", "power" => "germany", "at" => "bur", "destination" => { "province" => "gas", "coast" => nil }).to_h)
    germany.save_orders!(retreat.reload, { "bur" => move_text }, submit: true)
    retreat.reload.reveal!
    game2.reopen_latest!(1)
    germany.save_orders!(retreat.reload, { "bur" => "" }, submit: true)
    retreat.reload.reveal!

    results = described_class.new(retreat.reload)
    expect(changed_rows(results)).to eq([ [ "germany", "bur" ] ])
    expect(results.groups.flat_map(&:rows).first.order["type"]).to eq("disband") # the implied disband
    expect(results.taken_out_count).to eq(0)
  end

  it "matches equal outcomes one to one: two equal new rows against one old one leave one changed" do
    france.save_orders!(phase, { "par" => hold(:france, :par) }, submit: true)
    phase.reveal!
    results = results_for(phase)
    outcome = results.instance_variable_get(:@hash)["outcomes"].find { |o| o.dig("order", "power") == "france" }
    results.instance_variable_set(:@hash, { "outcomes" => [ outcome, outcome ] }) # a shape the engine would not store, to test the matching alone
    allow(results).to receive(:reopening).and_return(instance_double(Reopening, results: double(to_h: { "outcomes" => [ outcome ] })))

    expect(results.changed_count).to eq(1)
    expect(results.taken_out_count).to eq(0)
  end

  it "reads no saved order (AC-6.5; the gem boundary spec scans the app and the specs for the gem's names)" do
    source = File.read(Rails.root.join("app/models/phase_results.rb"))

    expect(source).not_to match(/SavedOrder|saved_orders?|orders_for/)
  end
end
