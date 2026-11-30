# frozen_string_literal: true

require "json"
require "trucebearer/adjudicator"
require_relative "../../support/board"

# Order::Build (Stories 3 and 9 of spec 037).
RSpec.describe TA::Order::Build do
  let(:fleet_build) { described_class.new(power: :russia, at: :stp, unit_type: :fleet, coast: :sc) }
  let(:army_build) { described_class.new(power: :russia, at: :mos, unit_type: :army) }

  it "has the hash form of the interface, a nil coast staying nil (AC-9.1)" do
    expect(fleet_build.to_h).to eq("format" => 1, "type" => "build", "power" => "russia", "at" => "stp",
                                   "unit_type" => "fleet", "coast" => "sc")
    expect(army_build.to_h).to eq("format" => 1, "type" => "build", "power" => "russia", "at" => "mos",
                                  "unit_type" => "army", "coast" => nil)
  end

  it "round-trips through JSON and TA::Order.from_h, and survives Marshal (AC-9.1)" do
    [fleet_build, army_build].each do |order|
      expect(TA::Order.from_h(JSON.parse(JSON.generate(order.to_h)))).to eq(order)
      expect(described_class.from_h(order.to_h)).to eq(order)
      expect(Marshal.load(Marshal.dump(order))).to eq(order)
      expect(order).to be_frozen
    end
  end

  it "is built for an army that names a coast and for a fleet that names none: checking judges them (AC-3.7)" do
    expect { described_class.new(power: :russia, at: :stp, unit_type: :army, coast: :nc) }.not_to raise_error
    expect { described_class.new(power: :russia, at: :stp, unit_type: :fleet) }.not_to raise_error
  end

  it "refuses a coast the province doesn't have, an unknown unit type and fields of the wrong kind (AC-3.7)" do
    bad = [{ at: :mos, unit_type: :fleet, coast: :nc }, { at: :stp, unit_type: :fleet, coast: :ec },
           { at: :stp, unit_type: :tank }, { at: :stp, unit_type: "fleet" }, { at: :stp, unit_type: :fleet, coast: "sc" },
           { at: :xyz, unit_type: :army }, { at: "mos", unit_type: :army }, { at: :mos, unit_type: nil }]
    bad.each do |fields|
      expect { described_class.new(power: :russia, **fields) }.to raise_error(TA::InvalidInput), fields.inspect
    end
    expect { described_class.new(power: :nobody, at: :mos, unit_type: :army) }.to raise_error(TA::InvalidInput)
  end

  it "raises on a wrong or missing key, a missing format and a type of another class (AC-9.1)" do
    good = army_build.to_h
    expect { described_class.from_h(good.reject { |key, _| key == "coast" }) }.to raise_error(TA::InvalidInput, /coast/)
    expect { described_class.from_h(good.merge("extra" => 1)) }.to raise_error(TA::InvalidInput, /extra/)
    expect { described_class.from_h(good.reject { |key, _| key == "format" }) }.to raise_error(TA::InvalidInput, /format/)
    expect { described_class.from_h(good.merge("type" => "hold")) }.to raise_error(TA::InvalidInput, /type/)
    expect { described_class.from_h(good.merge("unit_type" => "tank")) }.to raise_error(TA::InvalidInput, /tank/)
    expect { described_class.from_h(good.merge("coast" => "xx")) }.to raise_error(TA::InvalidInput, /xx/)
    expect { TA::Order.from_h(good.merge("type" => "built")) }.to raise_error(TA::InvalidInput, /built/)
  end

  it "leaves the hash form of the eight earlier classes as it was (AC-9.1)" do
    expect(TA::Order::Hold.new(power: :england, at: :lon).to_h).to eq("format" => 1, "type" => "hold", "power" => "england", "at" => "lon")
    expect(TA::Order::Retreat.new(power: :italy, at: :mar, destination: L.new(province: :gas)).to_h)
      .to eq("format" => 1, "type" => "retreat", "power" => "italy", "at" => "mar", "destination" => { "province" => "gas", "coast" => nil })
    expect(TA::Order::Disband.new(power: :italy, at: :mar).to_h).to eq("format" => 1, "type" => "disband", "power" => "italy", "at" => "mar")
  end
end
