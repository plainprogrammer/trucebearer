# frozen_string_literal: true

require "json"
require "trucebearer/adjudicator"
require_relative "../../support/board"
require_relative "../../support/adjusting"

# TA.adjudicate for the adjustment phase (Story 6 of spec 037).
RSpec.describe "TA.adjudicate in the adjustment phase" do
  def results(adjudication) = adjudication.outcomes.map { |outcome| [outcome.order.class.name.split("::").last, outcome.order.at, outcome.result, outcome.submitted] }
  def stands(adjudication) = adjudication.position.units.to_h { |unit| [unit.location.province, [unit.power, unit.type, unit.location.coast]] }
  def run(position, orders) = TA.adjudicate(position, orders)

  let(:russia) { adjustment_board(ownership: { mos: :russia, bud: :russia }) }          # two builds due, 6.I.7
  let(:germany) do                                                                           # one build due, 6.I.1
    adjustment_board(units: [Board.unit(:germany, :army, "pru"), Board.unit(:germany, :army, "sil")],
                     ownership: { kie: :germany, mun: :germany, war: :germany })
  end
  let(:france) do                                                                            # one disband due, 6.J.1
    adjustment_board(units: [Board.unit(:france, :army, "par"), Board.unit(:france, :army, "pic")], ownership: { par: :france })
  end

  it "places the legal builds, a fleet with its coast, and nothing else (AC-6.1)" do
    board = adjustment_board(ownership: { stp: :russia, mos: :russia, war: :russia })
    result = run(board, [bd(:russia, :stp, :fleet, :sc), bd(:russia, :mos, :army)])
    expect(results(result)).to eq([["Build", :stp, :succeeded, true], ["Build", :mos, :succeeded, true]])
    expect(stands(result)).to eq(stp: [:russia, :fleet, :sc], mos: [:russia, :army, nil])
  end

  it "carries out the first legal builds up to the count and ignores the later ones, whatever the province (AC-6.2, 6.I.1)" do
    result = run(germany, [bd(:germany, :war, :army), bd(:germany, :kie, :army), bd(:germany, :mun, :army)])
    expect(results(result)).to eq([["Build", :war, :void, true], ["Build", :kie, :succeeded, true], ["Build", :mun, :ignored, true]])
    expect(stands(result).keys).to eq(%i[kie pru sil])
  end

  it "ignores a second build in one province and a second disband of one unit, and never raises (AC-6.3, 6.I.7, 6.J.2)" do
    result = run(russia, [bd(:russia, :mos, :army), bd(:russia, :mos, :army)])
    expect(results(result)).to eq([["Build", :mos, :succeeded, true], ["Build", :mos, :ignored, true]])
    expect(stands(result)).to eq(mos: [:russia, :army, nil])
    board = adjustment_board(units: [Board.unit(:france, :army, "par"), Board.unit(:france, :fleet, "nth"), Board.unit(:france, :fleet, "eng")],
                             ownership: { par: :france })
    twice = run(board, [db(:france, :nth), db(:france, :nth)])
    expect(results(twice)).to eq([["Disband", :nth, :disbanded, true], ["Disband", :nth, :ignored, true], ["Disband", :eng, :disbanded, false]])
    expect(stands(twice).keys).to eq([:par])
  end

  it "carries out the first legal disbands up to the count and ignores the later ones (AC-6.4, 6.J.1)" do
    result = run(france, [db(:france, :gol), db(:france, :pic), db(:france, :par)])
    expect(results(result)).to eq([["Disband", :gol, :void, true], ["Disband", :pic, :disbanded, true], ["Disband", :par, :ignored, true]])
    expect(stands(result).keys).to eq([:par])
  end

  it "lets an order that fails checking use up nothing (AC-6.5, 6.B.14)" do
    board = adjustment_board(ownership: { stp: :russia })
    result = run(board, [bd(:russia, :stp, :fleet), bd(:russia, :stp, :army)])
    expect(results(result)).to eq([["Build", :stp, :void, true], ["Build", :stp, :succeeded, true]])
    expect(stands(result)).to eq(stp: [:russia, :army, nil])
  end

  it "removes the missing units by civil disorder, as implied disbands listed after the submitted ones by province (AC-6.6)" do
    board = adjustment_board(units: [Board.unit(:russia, :army, "pru"), Board.unit(:russia, :army, "lvn"), Board.unit(:russia, :army, "mos"),
                                     Board.unit(:france, :army, "par"), Board.unit(:france, :army, "pic"), Board.unit(:france, :army, "gas")],
                             ownership: { stp: :russia, mos: :russia, par: :france, bre: :france })
    result = run(board, [db(:france, :gas)])
    expect(results(result)).to eq([["Disband", :gas, :disbanded, true], ["Disband", :pru, :disbanded, false]])
    expect(stands(result).keys.sort).to eq(%i[lvn mos par pic])
    expect(result.outcomes.last.order).to eq(db(:russia, :pru))
    none = run(france, [])
    expect(results(none)).to eq([["Disband", :pic, :disbanded, false]])
  end

  it "makes no build for a power that orders fewer than its count, or none, and removes nobody (AC-6.7)" do
    board = adjustment_board(ownership: { mos: :russia, sev: :russia, stp: :russia, war: :russia })
    one = run(board, [bd(:russia, :mos, :army)])
    expect(results(one)).to eq([["Build", :mos, :succeeded, true]])
    expect(stands(one).size).to eq(1)
    expect(run(board, []).outcomes).to eq([])
    expect(run(board, []).position.units).to eq([])
  end

  it "voids orders of the wrong kind and leaves a power with nothing due alone (AC-6.8)" do
    board = adjustment_board(units: [Board.unit(:france, :army, "par"), Board.unit(:france, :army, "pic"), Board.unit(:italy, :army, "rom"),
                                     Board.unit(:russia, :army, "mos")],
                             ownership: { par: :france, rom: :italy, mos: :russia, sev: :russia, stp: :russia })
    wrong_kind = [bd(:france, :bre, :army), db(:russia, :mos), bd(:russia, :nap, :army), db(:italy, :rom)]
    expect(wrong_kind.map { |order| TA.check(board, order).reasons }).to eq([[:no_builds_due], [:no_disbands_due], [:not_home_center], [:no_disbands_due]])
    result = run(board, wrong_kind + [bd(:russia, :sev, :army)])
    expect(results(result)).to eq([["Build", :bre, :void, true], ["Disband", :mos, :void, true], ["Build", :nap, :void, true],
                                   ["Disband", :rom, :void, true], ["Build", :sev, :succeeded, true], ["Disband", :pic, :disbanded, false]])
    expect(stands(result).keys.sort).to eq(%i[mos par rom sev])
  end

  it "voids a movement order and a Retreat in an adjustment phase, and a Build or Disband elsewhere (AC-6.9)" do
    voided = run(france, [O::Hold.new(power: :france, at: :par), O::Retreat.new(power: :france, at: :par, destination: L.new(province: :bur))])
    expect(results(voided).first(2)).to eq([["Hold", :par, :void, true], ["Retreat", :par, :void, true]])
    movement = Board.position(Board.unit(:france, :army, "par"))
    with = run(movement, [bd(:france, :bre, :army), db(:france, :par)])
    without = run(movement, [])
    expect(results(with).first(2)).to eq([["Build", :bre, :void, true], ["Disband", :par, :void, true]])
    expect(with.position).to eq(without.position)
    expect { run(movement, [bd(:france, :par, :army), bd(:france, :par, :army)]) }.to raise_error(TA::InvalidInput, /two orders/)
    retreat = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat, ownership: {}, standoffs: [],
                               units: [Board.unit(:france, :army, "par")],
                               dislodged_units: [TA::DislodgedUnit.new(unit: Board.unit(:italy, :army, "mar"), attacker_from: :gas, by_convoy: false)])
    expect(results(run(retreat, [db(:france, :par)])).first).to eq(["Disband", :par, :void, true])
  end

  it "gives a valid next position in the adjustment phase, ownership untouched (AC-6.10)" do
    result = run(germany, [bd(:germany, :kie, :army)])
    position = result.position
    expect([position.phase, position.season, position.year, position.map]).to eq([:adjustment, :fall, 1901, "classic"])
    expect([position.ownership, position.dislodged_units, position.standoffs]).to eq([germany.ownership, [], []])
    expect(result.paradox).to be(false)
    expect(position.units.map { |unit| unit.location.province }.uniq.size).to eq(position.units.size)
    expect(TA::Adjudication.from_h(JSON.parse(JSON.generate(result.to_h)))).to eq(result)
  end

  it "resolves a position with nothing due to itself (AC-6.11)" do
    board = adjustment_board(units: [Board.unit(:italy, :army, "rom")], ownership: { rom: :italy })
    result = run(board, [])
    expect([result.outcomes, result.position]).to eq([[], board])
  end

  it "raises for arguments of the wrong class and not for two orders at one province (AC-6.12)" do
    expect { run(nil, []) }.to raise_error(TA::InvalidInput, /position/)
    expect { run(france, nil) }.to raise_error(TA::InvalidInput, /orders/)
    expect { run(france, [nil]) }.to raise_error(TA::InvalidInput, /nine/)
    expect { run(france, [db(:france, :pic), db(:france, :pic)]) }.not_to raise_error
    expect { run(france, [db(:france, :pic), bd(:france, :pic, :army)]) }.not_to raise_error
  end

  it "removes every unit of a power with no center, and judges a spring position alike (AC-6.13)" do
    board = adjustment_board(units: [Board.unit(:austria, :army, "vie"), Board.unit(:austria, :fleet, "tri")], ownership: {}, season: :spring)
    result = run(board, [])
    expect(results(result)).to eq([["Disband", :tri, :disbanded, false], ["Disband", :vie, :disbanded, false]])
    expect(result.position.units).to eq([])
  end

  it "makes no build when no home center is free, and leaves the position as it was (AC-6.14)" do
    blocked = adjustment_board(units: [Board.unit(:austria, :army, "ber"), Board.unit(:austria, :army, "kie"), Board.unit(:austria, :army, "mun")],
                               ownership: { ber: :germany, kie: :germany, mun: :germany, vie: :austria, bud: :austria, tri: :austria })
    expect(count_of(blocked, :germany).builds).to eq(3)
    expect(TA.legal_builds(blocked, :germany)).to eq([])
    result = run(blocked, [bd(:germany, :ber, :army), bd(:germany, :kie, :fleet), bd(:germany, :mun, :army)])
    expect(results(result).map { _1[2] }).to eq(%i[void void void])
    expect(result.position).to eq(blocked)
  end

  it "makes no build when none of the power's home centers is owned (AC-6.14)" do
    abroad = adjustment_board(units: [], ownership: { hol: :germany, bel: :germany })
    expect(count_of(abroad, :germany).builds).to eq(2)
    expect(TA.legal_builds(abroad, :germany)).to eq([])
    result = run(abroad, [bd(:germany, :ber, :army), bd(:germany, :hol, :army)])
    expect(results(result).map { _1[2] }).to eq(%i[void void])
    expect(TA.check(abroad, bd(:germany, :ber, :army)).reasons).to eq([:center_not_owned])
    expect(TA.check(abroad, bd(:germany, :hol, :army)).reasons).to eq([:not_home_center])
    expect(result.position).to eq(abroad)
  end

  it "drops a stale dislodged unit and standoff, and a dislodged unit doesn't block a build (AC-6.15)" do
    stale = TA::DislodgedUnit.new(unit: Board.unit(:germany, :army, "mun"), attacker_from: :boh, by_convoy: false)
    board = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :adjustment, ownership: { mun: :germany },
                             units: [], dislodged_units: [stale], standoffs: [:gal])
    expect(Board.verdict(board, bd(:germany, :mun, :army))).to eq([])
    result = run(board, [bd(:germany, :mun, :army)])
    expect(result.outcomes.map(&:result)).to eq([:succeeded])
    expect([result.position.dislodged_units, result.position.standoffs]).to eq([[], []])
    expect(stands(result)).to eq(mun: [:germany, :army, nil])
  end

  it "ranks a fleet on a split coast by its province, and a fleet before an army at one distance (AC-6.16)" do
    board = adjustment_board(units: [Board.unit(:turkey, :fleet, "bul/ec"), Board.unit(:turkey, :army, "ser")], ownership: { gre: :turkey })
    result = run(board, [])
    expect(results(result)).to eq([["Disband", :bul, :disbanded, false]])
    expect(stands(result).keys).to eq([:ser])
  end
end
