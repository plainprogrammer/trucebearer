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
end
