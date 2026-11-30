# frozen_string_literal: true

require "json"
require "trucebearer/adjudicator"
require_relative "../../support/board"
require_relative "../../support/retreating"

# The value objects the retreat phase adds or widens (Story 8 of spec 036).
RSpec.describe "retreat value objects" do
  let(:retreat) { O::Retreat.new(power: :italy, at: :mar, destination: L.new(province: :gas)) }
  let(:disband) { O::Disband.new(power: :italy, at: :mar) }

  describe "Order::Retreat and Order::Disband (AC-8.1)" do
    it "gives the hash forms of the contract" do
      expect(retreat.to_h).to eq("format" => 1, "type" => "retreat", "power" => "italy", "at" => "mar",
                                 "destination" => { "province" => "gas", "coast" => nil })
      expect(disband.to_h).to eq("format" => 1, "type" => "disband", "power" => "italy", "at" => "mar")
    end

    it "round trips through JSON and TA::Order.from_h" do
      [retreat, disband].each do |order|
        expect(O.from_h(JSON.parse(JSON.generate(order.to_h)))).to eq(order)
        expect(order.class.from_h(order.to_h)).to eq(order)
      end
    end

    it "keeps a coast on a fleet's destination and refuses malformed input" do
      fleet = O::Retreat.new(power: :france, at: :mao, destination: L.new(province: :spa, coast: :nc))
      expect(O.from_h(fleet.to_h)).to eq(fleet)
      expect { O.from_h(retreat.to_h.merge("at" => { "province" => "spa", "coast" => "nc" })) }.to raise_error(TA::InvalidInput, /"at"/)
      expect { O.from_h(retreat.to_h.reject { |key, _| key == "format" }) }.to raise_error(TA::InvalidInput, /"format"/)
      expect { O.from_h(disband.to_h.merge("extra" => 1)) }.to raise_error(TA::InvalidInput, /"extra"/)
      expect { O::Retreat.from_h(disband.to_h) }.to raise_error(TA::InvalidInput)
      expect { O::Disband.from_h(retreat.to_h) }.to raise_error(TA::InvalidInput)
      expect { O::Retreat.new(power: :italy, at: :mar, destination: :gas) }.to raise_error(TA::InvalidInput, /destination/)
    end

    it "survives Marshal frozen and equal" do
      [retreat, disband].each do |order|
        loaded = Marshal.load(Marshal.dump(order))
        expect(loaded).to eq(order)
        expect(loaded).to be_frozen
      end
    end
  end

  describe "TA::Outcome (AC-8.2)" do
    def outcome(order, result, submitted: true, dislodged: false)
      TA::Outcome.new(order: order, result: result, submitted: submitted, dislodged: dislodged)
    end

    it "gives a Retreat the results void, bounced and succeeded, and a Disband void and disbanded" do
      %i[void bounced succeeded].each { |result| expect(outcome(retreat, result).result).to eq(result) }
      %i[void disbanded].each { |result| expect(outcome(disband, result).result).to eq(result) }
      expect { outcome(retreat, :disbanded) }.to raise_error(TA::InvalidInput, /Retreat/)
      expect { outcome(disband, :succeeded) }.to raise_error(TA::InvalidInput, /Disband/)
      expect { outcome(O::Hold.new(power: :italy, at: :mar), :disbanded) }.to raise_error(TA::InvalidInput, /Hold/)
    end

    it "refuses dislodged: true on a retreat or disband outcome" do
      expect { outcome(retreat, :succeeded, dislodged: true) }.to raise_error(TA::InvalidInput, /dislodged/)
      expect { outcome(disband, :disbanded, dislodged: true) }.to raise_error(TA::InvalidInput, /dislodged/)
    end

    it "allows an implied outcome only as a held Hold or a disbanded Disband" do
      expect(outcome(disband, :disbanded, submitted: false).submitted).to be(false)
      expect(outcome(O::Hold.new(power: :italy, at: :mar), :held, submitted: false).submitted).to be(false)
      expect { outcome(disband, :void, submitted: false) }.to raise_error(TA::InvalidInput, /implied/)
      expect { outcome(retreat, :succeeded, submitted: false) }.to raise_error(TA::InvalidInput, /implied/)
    end

    it "round trips, with the new order and result" do
      built = outcome(retreat, :bounced)
      expect(TA::Outcome.from_h(JSON.parse(JSON.generate(built.to_h)))).to eq(built)
      expect(Marshal.load(Marshal.dump(built))).to eq(built)
    end
  end

  describe "TA::Adjudication (AC-8.5)" do
    let(:position) { retreat_board(units: [], dislodged: []) }

    def build(outcomes) = TA::Adjudication.new(outcomes: outcomes, paradox: false, position: position)

    def implied(at) = TA::Outcome.new(order: db(:italy, at), result: :disbanded, submitted: false, dislodged: false)

    it "accepts implied disbands after the submitted outcomes, in ascending province order" do
      submitted = TA::Outcome.new(order: rt(:italy, :mar, "gas"), result: :succeeded, submitted: true, dislodged: false)
      expect(build([submitted, implied(:ber), implied(:vie)]).outcomes.size).to eq(3)
      expect { build([implied(:vie), implied(:ber)]) }.to raise_error(TA::InvalidInput, /ascending/)
      expect { build([implied(:ber), submitted]) }.to raise_error(TA::InvalidInput, /after an implied/)
      expect { build([submitted, submitted]) }.to raise_error(TA::InvalidInput, /same power and province/)
    end
  end
end
