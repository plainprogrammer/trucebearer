require "rails_helper"
require_relative "../support/rules_helpers"

# What one power has to do, read from a position and a power alone.
RSpec.describe Duties do
  include RulesHelpers

  def provinces(units) = units.map { |unit| unit.location.province.to_s }.sort

  # An Austrian army in VIE with every way out taken but the one it came from, and an Austrian army in GRE with two free ways out.
  let(:retreat) do
    rules_position(
      units: [ [ :germany, :army, :vie ], [ :russia, :army, :bud ], [ :russia, :army, :gal ], [ :italy, :army, :tri ],
               [ :italy, :army, :tyr ], [ :turkey, :army, :bul ] ],
      phase: "retreat", dislodged: [ [ :austria, :army, :vie, :boh ], [ :austria, :army, :gre, :bul ] ]
    )
  end

  describe "a movement phase" do
    let(:position) { RulesEngine.starting_position }

    it "orders the power's own units" do
      duties = described_class.for(position, "england")

      expect(duties.kind).to eq(:movement)
      expect(duties.power).to eq("england")
      expect(provinces(duties.orderable_units)).to eq(%w[edi lon lvp])
      expect(duties.disband_only_units).to be_empty
      expect(duties.total).to eq(3)
      expect(duties.reasons).to be_empty
      expect(duties.shortfall(1)).to be_nil
    end

    it "is idle for a power with no unit, and says why" do
      lone = rules_position(units: [ [ :england, :army, :lon ] ])
      duties = described_class.for(lone, "france")

      expect(duties.orderable_units).to be_empty
      expect(duties).to be_idle
      expect(duties).not_to be_expected
      expect(duties.reasons).to eq([ "You have no units." ])
    end

    it "is not idle for a power with a unit" do
      expect(described_class.for(position, "england")).not_to be_idle
    end

    it "takes the power as a symbol or a string" do
      expect(described_class.for(position, :england).power).to eq("england")
    end
  end

  describe "a retreat phase" do
    it "offers the unit with an option and sets apart the one whose only order is the disband" do
      duties = described_class.for(retreat, "austria")

      expect(duties.kind).to eq(:retreat)
      expect(provinces(duties.orderable_units)).to eq(%w[gre])
      expect(provinces(duties.disband_only_units)).to eq(%w[vie])
      expect(duties).not_to be_idle
      expect(duties.total).to eq(1)
      expect(duties.reasons).to be_empty
    end

    it "finds the dislodged units and not the unit that took their province" do
      expect(described_class.for(retreat, "austria").orderable_units.map { |unit| unit.power.to_s }).to eq([ "austria" ])
      expect(described_class.for(retreat, "germany").orderable_units).to be_empty
    end

    it "is idle with the reason when the power has no dislodged unit" do
      duties = described_class.for(retreat, "england")

      expect(duties).to be_idle
      expect(duties.orderable_units).to be_empty
      expect(duties.reasons).to eq([ "None of your units was dislodged." ])
    end

    it "is idle, with the stuck units for its reasons, when every dislodged unit has nowhere to go" do
      stuck = rules_position(
        units: [ [ :germany, :army, :vie ], [ :russia, :army, :bud ], [ :russia, :army, :gal ], [ :italy, :army, :tri ], [ :italy, :army, :tyr ] ],
        phase: "retreat", dislodged: [ [ :austria, :army, :vie, :boh ] ]
      )
      duties = described_class.for(stuck, "austria")

      expect(duties).to be_idle
      expect(provinces(duties.disband_only_units)).to eq(%w[vie])
      expect(duties.reasons).to be_empty
    end
  end

  describe "an adjustment phase" do
    let(:russia_builds) do
      rules_position(units: [], ownership: { mos: :russia, sev: :russia, stp: :russia, war: :russia }, phase: "adjustment", season: "fall")
    end
    let(:france_disbands) do
      rules_position(units: [ [ :france, :army, :par ], [ :france, :army, :bur ] ], ownership: { par: :france }, phase: "adjustment", season: "fall")
    end

    it "lists the builds due and the free home centers" do
      duties = described_class.for(russia_builds, "russia")

      expect(duties.kind).to eq(:adjustment)
      expect([ duties.builds_due, duties.disbands_due ]).to eq([ 4, 0 ])
      expect(duties.build_provinces.sort).to eq(%w[mos sev stp war])
      expect(duties.orderable_units).to be_empty
      expect(duties.total).to eq(4)
      expect(duties).not_to be_idle
      expect(duties.reasons).to be_empty
    end

    it "counts a build only as far as there are free home centers" do
      crowded = rules_position(
        units: [ [ :russia, :army, :mos ], [ :russia, :army, :sev ], [ :russia, :army, :war ] ],
        ownership: { mos: :russia, sev: :russia, stp: :russia, war: :russia, nwy: :russia, swe: :russia, bud: :russia },
        phase: "adjustment", season: "fall"
      )
      duties = described_class.for(crowded, "russia")

      expect(duties.builds_due).to eq(4)
      expect(duties.build_provinces).to eq([ "stp" ])
      expect(duties.total).to eq(1)
    end

    it "lists the power's units when it has a disband due" do
      duties = described_class.for(france_disbands, "france")

      expect([ duties.builds_due, duties.disbands_due ]).to eq([ 0, 1 ])
      expect(provinces(duties.orderable_units)).to eq(%w[bur par])
      expect(duties.build_provinces).to be_empty
      expect(duties.total).to eq(1)
      expect(duties).not_to be_idle
    end

    it "counts a saved order for a home center it can build on or a unit it can order, and for nothing else (order_provinces)" do
      expect(described_class.for(russia_builds, "russia").order_provinces).to match_array(%w[mos sev stp war])
      expect(described_class.for(france_disbands, "france").order_provinces).to match_array(%w[bur par])
      expect(described_class.for(france_disbands, "england").order_provinces).to be_empty
    end

    it "names what its rows are about: builds when builds are due, else disbands (order_kind)" do
      expect(described_class.for(russia_builds, "russia").order_kind).to eq(:build)
      expect(described_class.for(france_disbands, "france").order_kind).to eq(:disband)
      expect(described_class.for(RulesEngine.starting_position, "france").order_kind).to eq(:movement)
      expect(described_class.for(retreat, "austria").order_kind).to eq(:retreat)
    end

    it "is idle when both counts are zero" do
      duties = described_class.for(france_disbands, "england")

      expect(duties).to be_idle
      expect(duties.reasons).to eq([ "You have no builds or disbands due." ])
    end

    it "is idle when it is owed a build and has no free home center" do
      full = rules_position(
        units: [ [ :russia, :army, :mos ], [ :russia, :army, :sev ], [ :russia, :army, :war ], [ :russia, :army, :stp ] ],
        ownership: { mos: :russia, sev: :russia, stp: :russia, war: :russia, nwy: :russia, swe: :russia, bud: :russia, rum: :russia },
        phase: "adjustment", season: "fall"
      )
      duties = described_class.for(full, "russia")

      expect(duties.builds_due).to eq(4)
      expect(duties).to be_idle
      expect(duties.reasons).to eq([ "You are owed 4 builds, but you have no free home center to build in." ])
    end

    it "says a single build in the singular" do
      one = rules_position(units: [ [ :russia, :army, :mos ], [ :russia, :army, :sev ], [ :russia, :army, :war ], [ :russia, :army, :stp ] ],
                           ownership: { mos: :russia, sev: :russia, stp: :russia, war: :russia, nwy: :russia }, phase: "adjustment", season: "fall")

      expect(described_class.for(one, "russia").reasons).to eq([ "You are owed 1 build, but you have no free home center to build in." ])
    end

    it "tells how far a count falls short of what is due, and says nothing when it does not" do
      builds = described_class.for(russia_builds, "russia")
      disbands = described_class.for(france_disbands, "france")
      two_disbands = described_class.for(rules_position(units: [ [ :france, :army, :par ], [ :france, :army, :bur ], [ :france, :army, :pic ] ],
                                                        ownership: { par: :france }, phase: "adjustment", season: "fall"), "france")

      expect(builds.shortfall(1)).to eq("You will build 1 of 4. A build you don't order is not made.")
      expect(builds.shortfall(4)).to be_nil
      expect(two_disbands.shortfall(1)).to eq("You will disband 1 of 2. The rest are made for you.")
      expect(disbands.shortfall(1)).to be_nil
    end

    context "when fewer home centers are free than builds are due" do
      let(:one_free) do
        rules_position(units: [ [ :england, :army, :lon ], [ :england, :army, :edi ], [ :england, :fleet, :nth ] ],
                       ownership: { lon: :england, edi: :england, lvp: :england, nwy: :england, swe: :england }, phase: "adjustment", season: "fall")
      end
      let(:builds) { described_class.for(one_free, "england") }

      it "orders at most the free home centers" do
        expect([ builds.builds_due, builds.total ]).to eq([ 2, 1 ])
      end

      it "says nothing once every build that can be ordered is chosen" do
        expect(builds.shortfall(1)).to be_nil
      end

      it "compares with what can be built, not with what is due, when fewer are chosen" do
        expect(builds.shortfall(0)).to eq("You will build 0 of 1. A build you don't order is not made.")
      end
    end
  end

  describe ".for_all" do
    it "returns the seven powers' duties in the gem's order from one count of the adjustment numbers" do
      allow(RulesEngine).to receive(:adjustment_counts).and_call_original

      all = described_class.for_all(retreat)

      expect(all.keys).to eq(RulesEngine.powers.map { |power| power.id.to_s })
      expect(all.fetch("austria")).not_to be_idle
      expect(all.fetch("england")).to be_idle
      expect(all.values.map(&:power)).to eq(all.keys)
      expect(RulesEngine).to have_received(:adjustment_counts).once
    end
  end

  it "stranded provinces are the seat page's disband-only units" do
    expect(described_class.stranded_provinces(retreat)).to eq(Set["vie"])
    expect(described_class.stranded_provinces(RulesEngine.starting_position)).to eq(Set.new)
  end

  it "reads a position and a power only: no order, no submission, no record" do
    source = File.read(Rails.root.join("app/models/duties.rb"))

    expect(source).not_to match(/saved_orders?|SavedOrder|orders_for|Submission|submissions/)
    expect(source.scan(/\b[A-Z]\w*::/)).to be_empty # no scoped constant, so no gem class
  end
end
