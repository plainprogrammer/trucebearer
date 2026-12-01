require "rails_helper"

# Spec 050 D6 (Phase 1): the draws record's shape, its append-only rule and what it answers about itself.
RSpec.describe Draw do
  let(:game) { Game.start!(host: host_account, power: "england").game }
  let(:phase) { game.phases.find_by(number: 1) }
  let(:discarded) { { "phase" => { "number" => 2, "title" => "Fall 1901 · Movement" }, "step_ins" => [], "seat_reissues" => [], "board_changes" => [], "drift_flags" => [] } }

  def build(**attributes)
    Draw.new({ phase: phase, reopenings_before: 0, discarded: discarded, position: phase.position }.merge(attributes))
  end

  describe "the shape of what the removed phase held (AC-5.4)" do
    it "accepts the reopening's shape" do
      expect(build).to be_valid
    end

    it "rejects a snapshot that is not a hash, lacks a key, has a key too many, or holds a list that is not one" do
      expect(build(discarded: "x")).not_to be_valid
      expect(build(discarded: { "x" => 1 })).not_to be_valid
      expect(build(discarded: discarded.except("phase"))).not_to be_valid
      expect(build(discarded: discarded.merge("orders" => []))).not_to be_valid
      expect(build(discarded: discarded.merge("step_ins" => {}))).not_to be_valid
      expect(build(discarded: discarded.merge("board_changes" => nil))).not_to be_valid
      expect(build(discarded: discarded.except("drift_flags"))).not_to be_valid
      expect(build(discarded: discarded.merge("drift_flags" => nil))).not_to be_valid
    end

    it "reads the one shape the reopening keeps, so a record that gains a key changes it once" do
      expect(Reopening::DISCARDED_KEYS).to eq(%w[board_changes drift_flags phase seat_reissues step_ins])
      expect(Reopening::DISCARDED_LISTS).to eq(%w[step_ins seat_reissues board_changes drift_flags])

      stub_const("Reopening::DISCARDED_KEYS", (Reopening::DISCARDED_KEYS + [ "extra" ]).sort.freeze)

      expect(build).not_to be_valid
      expect(build(discarded: discarded.merge("extra" => 1))).to be_valid
    end
  end

  describe "append-only (AC-5.4)" do
    it "can't be changed or removed, and holds no column for an order, a count of orders or a token" do
      row = build.tap(&:save!)

      expect { row.update!(reopenings_before: 3) }.to raise_error(ActiveRecord::ReadOnlyRecord)
      expect { row.destroy }.to raise_error(ActiveRecord::ReadOnlyRecord)
      expect { row.reload.update_column(:reopenings_before, 3) }.to raise_error(ActiveRecord::ActiveRecordError)
      expect(Draw.count).to eq(1)
      expect(Draw.column_names).to match_array(%w[id phase_id reopenings_before discarded position created_at])
    end

    it "keeps its position in the hash form and reads it back as a position" do
      row = build.tap(&:save!)

      expect(Draw.find(row.id).position).to eq(phase.position)
      expect(Draw.connection.select_value("select position from draws where id = #{row.id}")).to include('"format"')
    end
  end

  describe "what it answers about itself (D4, D6)" do
    it "is a draw, shown to a seat" do
      row = build

      expect(row.kind).to eq(:draw)
      expect(row.host_only?).to be(false)
    end

    it "ranks just before its phase's next reopening: the reopening's rank is twice its number" do
      expect(build(reopenings_before: 0).rank).to eq(1)
      expect(build(reopenings_before: 1).rank).to eq(3)
    end

    it "is withdrawn when its phase has more reopenings than it had then, counted from the database when it was not told" do
      phase.reveal!
      row = build(phase: phase.reload).tap(&:save!)

      expect(row).not_to be_withdrawn

      game.reopen_latest!(1) # takes the reveal back, which is what withdraws a draw of this phase

      expect(Draw.find(row.id)).to be_withdrawn
    end

    it "takes the count it was told, and asks nothing" do
      row = build.tap(&:save!)

      row.reopenings_now = 1
      expect(row).to be_withdrawn
      row.reopenings_now = 0
      expect(row).not_to be_withdrawn
    end
  end
end
