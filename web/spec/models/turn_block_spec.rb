require "rails_helper"

RSpec.describe TurnBlock do
  Own = Struct.new(:idle?, :order_kind, :total)

  # One row for each of the seven powers: :sub Submitted, :out Not submitted, :abs Absent (the default), :nil Nothing to do.
  def statuses(**rows)
    RulesEngine.powers.map do |power|
      id = power.id.to_s
      row = rows.fetch(id.to_sym, :abs)
      Phase::Status.new(power: id, submitted: row == :sub, idle: row == :nil, absent: row == :abs)
    end
  end

  def state(rows, idle: false, host: false)
    TurnBlock.for_seat(power: "england", duties: Own.new(idle, :movement, 3), ordered: 1, statuses: statuses(**rows), host: host).state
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

  it "carries the seat's own count" do
    block = TurnBlock.for_seat(power: "england", duties: Own.new(false, :build, 2), ordered: 1, statuses: statuses(england: :out), host: false)

    expect([ block.order_kind, block.ordered, block.total ]).to eq([ :build, 1, 2 ])
  end
end
