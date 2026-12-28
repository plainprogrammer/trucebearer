require "rails_helper"
require_relative "../support/rules_helpers"

# PhaseResults built from a reopening's record shows the results the reopening replaced, from the position they came from,
# and reads only the two hash forms.
RSpec.describe PhaseResults, "built from a replaced set" do
  include RulesHelpers

  let(:game) { Game.start!(host: host_account, power: "england").game }
  let(:england) { game.seats.find_by(power: "england") }
  let!(:france) { game.take_seat!("france").first }
  let(:phase) { game.phases.find_by(number: 1) }

  def hold(power, at) = json_of(rules_order(:hold, power, at))

  def groups_of(results) = results.groups

  # Phase 1 revealed with England moving, reopened, corrected to a hold and revealed again. Returns what the phase's own results were before the reopening.
  def reveal_reopen_reveal!
    france.save_orders!(phase, { "par" => hold(:france, :par) }, submit: true)
    england.save_orders!(phase, { "lon" => json_of(move(:england, :lon, :nth)) }, submit: true)
    phase.reveal!
    before = described_class.new(phase.reload)
    game.reopen_latest!(1)
    england.save_orders!(phase.reload, { "lon" => hold(:england, :lon) }, submit: true)
    phase.reload.reveal!
    before
  end

  it "has rows equal to the rows the phase's own results had before the reopening" do
    before = reveal_reopen_reveal!
    replaced = described_class.new(phase.reload, replaced: phase.replaced_by(1))

    expect(groups_of(replaced)).to eq(groups_of(before))
    expect(groups_of(replaced)).not_to eq(groups_of(described_class.new(phase)))
    expect(replaced.banners).to eq(before.banners)
    expect(replaced.paradox?).to eq(before.paradox?)
  end

  it "carries no changed marker, though the phase's own results do" do
    reveal_reopen_reveal!
    replaced = described_class.new(phase.reload, replaced: phase.replaced_by(1))

    expect(replaced).not_to be_reopened
    expect(replaced.reopening).to be_nil
    expect(replaced.changed_count).to eq(0)
    expect(groups_of(replaced).flat_map(&:rows).map(&:changed)).to all(be(false))
    expect(described_class.new(phase)).to be_reopened # the original keeps its memo and its marker
    expect(described_class.new(phase).changed_count).to eq(1)
  end

  it "reads only hash forms: the results' and the position's, and no association of the phase" do
    reveal_reopen_reveal!
    record = phase.replaced_by(1)
    stand_in = Struct.new(:results, :position)
    wrapped = ->(value) { Struct.new(:to_h).new(value.to_h) }
    swapped = stand_in.new(wrapped.call(record.results), wrapped.call(record.position))
    allow(phase).to receive(:reopenings).and_raise("a replaced set must not ask the phase for its reopenings")
    allow(phase).to receive(:adjudication).and_raise("a replaced set must not read the phase's own results")

    results = described_class.new(phase, replaced: swapped)
    expect(groups_of(results).flat_map(&:rows).size).to be > 1
    expect(results).not_to be_reopened
  end

  it "reads the starting units from the record's position and not from the phase's" do
    reveal_reopen_reveal!
    record = phase.replaced_by(1)
    other = record.position.to_h.merge("units" => [])
    swapped = Struct.new(:results, :position).new(record.results, Struct.new(:to_h).new(other))

    rows = described_class.new(phase.reload, replaced: swapped).groups.flat_map(&:rows)
    expect(rows.map(&:unit)).to all(be_nil)
    expect(described_class.new(phase.reload, replaced: record).groups.flat_map(&:rows).map(&:unit)).to all(be_present)
  end

  it "refuses an open phase, with or without a record" do
    open = game.phases.find_by(number: 1)

    expect { described_class.new(open, replaced: nil) }.to raise_error(ArgumentError)
  end

  describe "Phase#replaced_by" do
    it "gives the reopening by its number among the phase's reopenings, 1 for the first, and nil beyond them" do
      reveal_reopen_reveal!
      game.reopen_latest!(1)
      phase.reload.reveal!

      expect(phase.reopenings.to_a.size).to eq(2)
      expect(phase.replaced_by(1)).to eq(phase.reopenings.first)
      expect(phase.replaced_by(2)).to eq(phase.reopenings.last)
      expect(phase.replaced_by(3)).to be_nil
    end
  end

  it "draws the replaced set of a phase that is open again, and still refuses that phase's own results" do
    reveal_reopen_reveal!
    game.reopen_latest!(1)

    expect(described_class.new(phase.reload, replaced: phase.replaced_by(1)).groups).not_to be_empty
    expect { described_class.new(phase) }.to raise_error(ArgumentError)
  end
end
