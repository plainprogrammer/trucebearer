# frozen_string_literal: true

require "json"
require "trucebearer/adjudicator"
require_relative "../../support/board"
require_relative "../../support/adjusting"

# The value objects the adjustment phase adds or widens (Story 9 of spec 037).
RSpec.describe "adjustment value objects" do
  describe TA::AdjustmentCount do
    def count(**fields) = described_class.new(**{ power: :france, centers: 1, units: 2, builds: 0, disbands: 1 }.merge(fields))

    it "is immutable and compares by value (AC-9.3)" do
      expect(count).to be_frozen
      expect(count).to eq(count)
      expect { count.instance_variable_set(:@units, 9) }.to raise_error(FrozenError)
    end

    it "refuses numbers that break the rule: builds is centers - units when positive, disbands the other way (AC-9.3)" do
      [{ builds: 1 }, { disbands: 0 }, { centers: 2, units: 2, disbands: 1 }, { centers: 3, units: 1, builds: 1, disbands: 0 },
       { centers: -1 }, { units: -1 }, { centers: 1.0 }, { units: "2" }, { power: :nobody }, { power: "france" },
       { centers: 1, units: 2, builds: 1, disbands: 1 }].each do |bad|
        expect { count(**bad) }.to raise_error(TA::InvalidInput), bad.inspect
      end
    end

    it "accepts the three shapes: owed builds, owed disbands, nothing owed (AC-9.3)" do
      expect(count(centers: 3, units: 1, builds: 2, disbands: 0).builds).to eq(2)
      expect(count(centers: 1, units: 4, builds: 0, disbands: 3).disbands).to eq(3)
      expect(count(centers: 2, units: 2, builds: 0, disbands: 0).builds).to eq(0)
    end
  end

  describe TA::Outcome do
    let(:build) { O::Build.new(power: :russia, at: :mos, unit_type: :army) }
    let(:disband) { O::Disband.new(power: :france, at: :par) }

    it "gives Build the results void, succeeded and ignored, and Disband void, disbanded and ignored (AC-9.2)" do
      %i[void succeeded ignored].each { |result| expect(described_class.new(order: build, result: result, submitted: true, dislodged: false).result).to eq(result) }
      %i[void disbanded ignored].each { |result| expect(described_class.new(order: disband, result: result, submitted: true, dislodged: false).result).to eq(result) }
      %i[held bounced disbanded given].each do |result|
        expect { described_class.new(order: build, result: result, submitted: true, dislodged: false) }.to raise_error(TA::InvalidInput)
      end
    end

    it "gives no other class the result :ignored (AC-9.2)" do
      [O::Hold.new(power: :england, at: :lon), O::Move.new(power: :england, at: :lon, destination: L.new(province: :nth)),
       O::Retreat.new(power: :italy, at: :mar, destination: L.new(province: :gas))].each do |order|
        expect { described_class.new(order: order, result: :ignored, submitted: true, dislodged: false) }.to raise_error(TA::InvalidInput)
      end
    end

    it "refuses a dislodged Build and keeps the earlier rules, implied outcomes included (AC-9.2)" do
      expect { described_class.new(order: build, result: :succeeded, submitted: true, dislodged: true) }.to raise_error(TA::InvalidInput)
      expect { described_class.new(order: build, result: :succeeded, submitted: false, dislodged: false) }.to raise_error(TA::InvalidInput)
      expect(described_class.new(order: disband, result: :disbanded, submitted: false, dislodged: false).submitted).to be(false)
      expect(described_class::RESULTS.last).to eq(:ignored)
      expect(described_class::RESULTS.size).to eq(11)
    end
  end

  describe TA::Adjudication do
    let(:board) { adjustment_board(units: [], ownership: {}) }
    def outcome(order, result, submitted = true) = TA::Outcome.new(order: order, result: result, submitted: submitted, dislodged: false)
    let(:twice) { [outcome(bd(:russia, :mos, :army), :succeeded), outcome(bd(:russia, :mos, :army), :ignored)] }

    it "accepts two submitted outcomes for one power and province in an adjustment result only (AC-9.5)" do
      expect { described_class.new(outcomes: twice, paradox: false, position: board) }.not_to raise_error
      movement = TA::Position.from_h(board.to_h.merge("phase" => "movement"))
      expect { described_class.new(outcomes: twice, paradox: false, position: movement) }.to raise_error(TA::InvalidInput, /same power and province/)
    end

    it "rejects :ignored and a Build that isn't void outside an adjustment phase, and an implied Hold inside one (AC-9.5)" do
      retreat = TA::Position.from_h(board.to_h.merge("phase" => "retreat"))
      ignored = [outcome(O::Disband.new(power: :france, at: :par), :ignored)]
      expect { described_class.new(outcomes: ignored, paradox: false, position: retreat) }.to raise_error(TA::InvalidInput, /ignored/)
      expect { described_class.new(outcomes: [outcome(bd(:russia, :mos, :army), :succeeded)], paradox: false, position: retreat) }.to raise_error(TA::InvalidInput, /build/i)
      expect { described_class.new(outcomes: [outcome(bd(:russia, :mos, :army), :void)], paradox: false, position: retreat) }.not_to raise_error
      implied = [outcome(O::Hold.new(power: :france, at: :par), :held, false)]
      expect { described_class.new(outcomes: implied, paradox: false, position: board) }.to raise_error(TA::InvalidInput, /implied hold/)
    end

    it "keeps the other rules: a submitted outcome after an implied one, and implied outcomes in province order (AC-9.5)" do
      implied = outcome(O::Disband.new(power: :france, at: :par), :disbanded, false)
      expect { described_class.new(outcomes: [implied, outcome(bd(:russia, :mos, :army), :succeeded)], paradox: false, position: board) }.to raise_error(TA::InvalidInput, /implied/)
      later = outcome(O::Disband.new(power: :france, at: :bre), :disbanded, false)
      expect { described_class.new(outcomes: [implied, later], paradox: false, position: board) }.to raise_error(TA::InvalidInput, /ascending/)
    end

    it "round-trips an adjustment result through JSON (AC-6.10)" do
      result = described_class.new(outcomes: twice, paradox: false, position: board)
      expect(described_class.from_h(JSON.parse(JSON.generate(result.to_h)))).to eq(result)
    end
  end
end
