require "rails_helper"

# The summaries of the closed sections (docs/design-system.md, "Closed section").
RSpec.describe FoldHelper, type: :helper do
  def row(result, dislodged: false, changed: false, type: "hold")
    PhaseResults::Row.new(order: { "type" => type }, power: "england", province: "lon", unit: nil, result: result, submitted: true, dislodged: dislodged, changed: changed)
  end

  def group(power, *rows) = PhaseResults::Group.new(power: power, rows: rows)

  let(:entered) { Absence::Note.new("england", :host, nil, nil) }
  let(:nobody) { double(note_for: nil) }

  describe "#power_summary" do
    it "counts each tag word, dislodged first and the rest in the tag table's order" do
      rows = [ row("held"), row("held"), row("bounced"), row("held", dislodged: true), row("cut", dislodged: true) ]

      expect(helper.power_summary(group("england", *rows), nil)).to eq("2 dislodged, 1 bounced, 2 held, 1 support cut")
    end

    # "Given" says nothing away from its order, and both a support and a convoy can be given.
    it "names what was given, a support or a convoy" do
      rows = [ row("given", type: "convoy"), row("given", type: "support_move"), row("given", type: "support_hold"), row("held") ]

      expect(helper.power_summary(group("england", *rows), nil)).to eq("1 held, 1 convoy given, 2 support given")
    end

    it "says no orders for a group with no rows" do
      expect(helper.power_summary(group("england"), nil)).to eq("no orders")
    end

    it "ends with the changed rows and then the host's entry" do
      expect(helper.power_summary(group("england", row("held", changed: true)), entered)).to eq("1 held, 1 changed, entered by the host")
    end

    it "says nothing of a note that is not the host's" do
      silent = Absence::Note.new("england", :silent, :held, nil)

      expect(helper.power_summary(group("england", row("held")), silent)).to eq("1 held")
    end
  end

  describe "#other_powers_summary" do
    it "counts the groups and their rows, in the singular for one" do
      expect(helper.other_powers_summary([ group("austria", row("held")) ], nobody)).to eq("1 power, 1 order")
      expect(helper.other_powers_summary([ group("austria", row("held")), group("italy", row("held"), row("bounced")) ], nil))
        .to eq("2 powers, 3 orders")
    end

    it "adds the dislodged rows and the host's entry when there are any" do
      absence = double
      allow(absence).to receive(:note_for) { |power| entered if power == "england" }
      groups = [ group("austria", row("held", dislodged: true)), group("england") ]

      expect(helper.other_powers_summary(groups, absence)).to eq("2 powers, 1 order, 1 dislodged, entered by the host")
    end
  end

  describe "#own_group_first" do
    let(:groups) { %w[austria england france].map { |power| group(power) } }

    it "moves the power's group to the front and keeps the order of the rest" do
      expect(helper.own_group_first(groups, "france").map(&:power)).to eq(%w[france austria england])
    end

    it "changes nothing without a power, or for a power with no group" do
      expect(helper.own_group_first(groups, nil)).to eq(groups)
      expect(helper.own_group_first(groups, "italy")).to eq(groups)
    end
  end

  it "counts the earlier phases" do
    expect([ helper.phases_summary(1), helper.phases_summary(4) ]).to eq([ "1 phase", "4 phases" ])
  end

  it "counts the seats a player has, and the rest only when there are any" do
    held = ->(count) { RulesEngine.powers.first(count).to_h { |power| [ power.id.to_s, double(held?: true) ] } }

    expect(helper.seats_summary(held.call(7))).to eq("7 held")
    expect(helper.seats_summary(held.call(5).merge("turkey" => double(held?: false)))).to eq("5 held, 2 not held")
  end

  it "names the controls inside the last section, and none when there is none" do
    expect(helper.game_change_summary(edit: true, draw: true, reopen: true, retire: true)).to eq("edit the board, draw, reopen, retire")
    expect(helper.game_change_summary(edit: false, draw: false, reopen: true, retire: true)).to eq("reopen, retire")
    expect(helper.game_change_summary(edit: false, draw: false, reopen: false, retire: false)).to eq("")
  end
end
