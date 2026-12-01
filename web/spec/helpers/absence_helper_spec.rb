require "rails_helper"

# Spec 048 D6, D8 and the Words table: the notes' sentences, and the groups a results section draws.
RSpec.describe AbsenceHelper, type: :helper do
  def note(kind, defaults = nil, count = nil, power: "france") = Absence::Note.new(power, kind, defaults, count)

  describe "#absence_sentences" do
    it "says who and what the defaults did, in the Words table's sentences" do
      expect(helper.absence_sentences(note(:nobody, :held))).to eq([ "Nobody held France.", "Civil disorder: its units held." ])
      expect(helper.absence_sentences(note(:silent, :held))).to eq([ "France sent no orders.", "Civil disorder: its units held." ])
      expect(helper.absence_sentences(note(:nobody, :disbanded))).to eq([ "Nobody held France.", "Civil disorder: its dislodged units were disbanded." ])
    end

    it "words builds and disbands by count" do
      expect(helper.absence_sentences(note(:nobody, :builds, 1)).last).to eq("Civil disorder: it was owed 1 build, and none were made.")
      expect(helper.absence_sentences(note(:nobody, :builds, 3)).last).to eq("Civil disorder: it was owed 3 builds, and none were made.")
      expect(helper.absence_sentences(note(:silent, :disbands, 1)).last).to eq("Civil disorder: it owed 1 disband, and the engine chose which units to remove.")
      expect(helper.absence_sentences(note(:silent, :disbands, 2)).last).to eq("Civil disorder: it owed 2 disbands, and the engine chose which units to remove.")
    end

    it "says only that the host entered the orders of a host-entered power" do
      expect(helper.absence_sentences(note(:host))).to eq([ "Entered by the host." ])
    end
  end

  describe "#groups_with_notes" do
    let(:group) { ->(power, dislodged = false) { PhaseResults::Group.new(power: power, rows: [ Struct.new(:dislodged).new(dislodged) ]) } }
    let(:results) { double(groups: [ group.("austria"), group.("germany", true) ]) }
    let(:absence) { double(note_for: nil) }

    before { allow(absence).to receive(:note_for).with("france").and_return(note(:nobody, :builds, 2)) }

    it "adds an empty group for a power with a note and no rows, in the gem's order" do
      groups = helper.groups_with_notes(results, absence, reading: false)

      expect(groups.map(&:power)).to eq(%w[austria france germany])
      expect(groups[1].rows).to eq([])
    end

    it "keeps the groups holding a dislodged unit first in the host's reading view, then the rest in the gem's order" do
      groups = helper.groups_with_notes(results, absence, reading: true)

      expect(groups.map(&:power)).to eq(%w[germany austria france])
    end

    it "adds nothing when no power has a note" do
      expect(helper.groups_with_notes(results, double(note_for: nil), reading: false)).to eq(results.groups)
    end
  end
end
