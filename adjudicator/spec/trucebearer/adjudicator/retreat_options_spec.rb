# frozen_string_literal: true

require "trucebearer/adjudicator"
require_relative "../../support/board"
require_relative "../../support/retreating"

# TA.retreat_options: where a dislodged unit may retreat (Stories 1 and 2 of spec 036).
# The first example of docs/interface.md `## Retreats` is the first spec of the feature.
RSpec.describe "TA.retreat_options" do
  # The movement phase of 6.H.11: France's army in Gascony takes Marseilles by convoy.
  let(:after_movement) do
    units = [u(:france, :army, "gas"), u(:france, :army, "bur"), u(:france, :fleet, "mao"),
             u(:france, :fleet, "wes"), u(:france, :fleet, "gol"), u(:italy, :army, "mar")]
    orders = [mvc(:france, :gas, :mar), sm(:france, :bur, :gas, :mar), cv(:france, :mao, :gas, :mar),
              cv(:france, :wes, :gas, :mar), cv(:france, :gol, :gas, :mar)]
    run(units, orders).position
  end

  it "offers the origin of a convoyed attack, with the other open neighbors (AC-1.1)" do
    expect(TA.retreat_options(after_movement, u(:italy, :army, "mar"))).to eq(locations("gas", "pie", "spa"))
  end
end
