require "rails_helper"
require_relative "../support/rules_helpers"

# Which of a seat's moves its own saved orders carry by sea, with every other unit holding.
RSpec.describe OwnConvoys do
  include RulesHelpers

  let(:position) { rules_position(units: [ [ :england, :army, :lon ], [ :england, :fleet, :nth ] ]) }
  let(:army) { move(:england, :lon, :nwy) }
  let(:fleet) { rules_order(:convoy, :england, :nth, from: "lon", to: "nwy") }

  def carried(position, *orders) = described_class.provinces(position, orders.to_h { |order| [ order.to_h["at"], order ] })

  it "one fleet of the seat's own carries the move" do
    expect(carried(position, army, fleet)).to eq(Set["lon"])
  end

  it "carries a move over two fleets only when both are ordered" do
    two = rules_position(units: [ [ :england, :army, :lon ], [ :england, :fleet, :eng ], [ :england, :fleet, :mao ] ])
    to_portugal = move(:england, :lon, :por)
    channel = rules_order(:convoy, :england, :eng, from: "lon", to: "por")
    atlantic = rules_order(:convoy, :england, :mao, from: "lon", to: "por")

    expect(carried(two, to_portugal, channel)).to eq(Set.new)
    expect(carried(two, to_portugal, channel, atlantic)).to eq(Set["lon"])
  end

  it "carries nothing for a convoy of another destination or another army" do
    two_armies = rules_position(units: [ [ :england, :army, :lon ], [ :england, :army, :yor ], [ :england, :fleet, :nth ] ])

    expect(carried(two_armies, army, rules_order(:convoy, :england, :nth, from: "lon", to: "den"))).to eq(Set.new)
    expect(carried(two_armies, army, rules_order(:convoy, :england, :nth, from: "yor", to: "nwy"))).to eq(Set.new)
  end

  it "does not count a move that is no longer legal" do
    moved = rules_position(units: [ [ :england, :army, :wal ], [ :england, :fleet, :nth ] ]) # no army in LON any more

    expect(carried(moved, army, fleet)).to eq(Set.new)
  end

  it "reports a fleet's own move and a walked move beside the carried one, by province" do
    three = rules_position(units: [ [ :england, :army, :lon ], [ :england, :fleet, :nth ], [ :england, :army, :lvp ], [ :england, :fleet, :bar ] ])

    expect(carried(three, army, fleet, move(:england, :lvp, :wal), move(:england, :bar, :stp, :nc))).to eq(Set["lon", "lvp", "bar"])
  end

  it "adjudicates only in a movement phase with a saved convoy" do
    allow(RulesEngine).to receive(:adjudicate).and_call_original
    retreat = rules_position(units: [ [ :germany, :army, :vie ] ], phase: "retreat", dislodged: [ [ :austria, :army, :vie, :boh ] ])

    carried(position, army)
    carried(position)
    carried(retreat, fleet)
    expect(RulesEngine).not_to have_received(:adjudicate)

    carried(position, army, fleet)
    expect(RulesEngine).to have_received(:adjudicate).once
  end
end
