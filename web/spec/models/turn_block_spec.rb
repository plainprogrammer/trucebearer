require "rails_helper"

RSpec.describe TurnBlock do
  Own = Struct.new(:idle?, :order_kind, :total)

  # One row for each of the seven powers: :sub Submitted, :out Not submitted, :abs Absent (the default), :nil Nothing to do.
  def statuses(first_turn: false, **rows)
    RulesEngine.powers.map do |power|
      id = power.id.to_s
      row = rows.fetch(id.to_sym, :abs)
      Phase::Status.new(power: id, submitted: row == :sub, idle: row == :nil, absent: row == :abs, first_turn: first_turn)
    end
  end

  def state(rows, idle: false, host: false, first_turn: false)
    TurnBlock.for_seat(power: "england", duties: Own.new(idle, :movement, 3), ordered: 1,
                       statuses: statuses(first_turn: first_turn, **rows), host: host).state
  end

  it "says turn while this seat and another have not submitted" do
    expect(state({ england: :out, france: :out, germany: :sub })).to eq(:turn)
  end

  it "says last when only this seat's row reads Not submitted and another reads Submitted" do
    expect(state({ england: :out, france: :sub })).to eq(:last)
  end

  it "says turn, not last, when no other row reads Submitted" do
    expect(state({ england: :out })).to eq(:turn)
  end

  it "says waiting for a submitted seat while another row reads Not submitted" do
    expect(state({ england: :sub, france: :out })).to eq(:waiting)
  end

  it "says all in for a submitted seat when no row reads Not submitted" do
    expect(state({ england: :sub, france: :sub })).to eq(:all_in)
  end

  it "says idle for a seat with nothing to order, whatever the others have done" do
    expect(state({ england: :nil, france: :out }, idle: true)).to eq(:idle)
    expect(state({ england: :nil, france: :sub }, idle: true)).to eq(:idle)
  end

  it "says the table is waiting to the host once no row reads Not submitted, idle or not" do
    expect(state({ england: :sub, france: :sub }, host: true)).to eq(:table_waiting)
    expect(state({ england: :nil, france: :sub }, idle: true, host: true)).to eq(:table_waiting)
  end

  it "does not wait for Absent or Nothing to do rows" do
    expect(TurnBlock.table_waiting?(statuses(england: :sub, france: :nil))).to be(true)
    expect(TurnBlock.table_waiting?(statuses(england: :sub, france: :out))).to be(false)
  end

  # A table is still filling while a row reads "Not joined" (docs/behavior/orders.md, "The turn block").
  describe "a table still filling" do
    it "is one with an absent row in the first turn" do
      expect(TurnBlock.still_filling?(statuses(first_turn: true, england: :sub))).to be(true)
      expect(TurnBlock.still_filling?(statuses(england: :sub))).to be(false)
    end

    it "tells the host and a player apart when no one is left" do
      rows = { england: :sub, france: :sub }

      expect(state(rows, first_turn: true, host: true)).to eq(:table_filling)
      expect(state(rows, first_turn: true)).to eq(:joined_in)
      expect(state({ england: :nil, france: :sub }, first_turn: true, idle: true, host: true)).to eq(:table_filling)
      expect(state({ england: :nil, france: :sub }, first_turn: true, idle: true)).to eq(:idle)
    end

    it "tells a last player it is their turn, and a last host that the table waits" do
      rows = { england: :out, france: :sub }

      expect(state(rows, first_turn: true)).to eq(:turn)
      expect(state(rows, first_turn: true, host: true)).to eq(:last)
    end
  end

  it "is not changed by absent rows in a later turn" do
    expect(state({ england: :sub }, host: true)).to eq(:table_waiting)
    expect(state({ england: :sub })).to eq(:all_in)
    expect(state({ england: :out, france: :sub })).to eq(:last)
  end

  it "says the usual states in a first turn with every seat joined" do
    full = RulesEngine.powers.to_h { |power| [ power.id.to_sym, :sub ] }

    expect(state(full, first_turn: true)).to eq(:all_in)
    expect(state(full, first_turn: true, host: true)).to eq(:table_waiting)
  end

  it "carries the seat's own count" do
    block = TurnBlock.for_seat(power: "england", duties: Own.new(false, :build, 2), ordered: 1, statuses: statuses(england: :out), host: false)

    expect([ block.order_kind, block.ordered, block.total ]).to eq([ :build, 1, 2 ])
  end
end
