require "rails_helper"
require_relative "../support/rules_helpers"
require_relative "../support/whole_game"

# The whole-game system specs find a unit's row by its words, coast included, so a script line must name the coast the unit is on.
RSpec.describe WholeGame do
  include RulesHelpers
  include WholeGame

  let(:position) { rules_position(units: [ [ :russia, :fleet, :stp, :sc ] ]) }

  it "reads the unit's own coast from a line" do
    expect(parse_line("F stp/sc-bot").from_coast).to eq("sc")
    expect(parse_line("F sev-rum").from_coast).to be_nil
  end

  it "refuses a line whose coast is not the unit's, before any browser taps it" do
    expect { resolve_order(position, "russia", "F stp/nc-bot") }.to raise_error(ArgumentError, /coast/)
    expect { resolve_order(position, "russia", "F stp-bot") }.to raise_error(ArgumentError, /coast/)
    expect(resolve_order(position, "russia", "F stp/sc-bot")["type"]).to eq("move")
  end
end
