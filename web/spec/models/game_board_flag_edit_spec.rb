require "rails_helper"

# Spec 049 Story 4 (D5): a board edit ends the open flags of the powers it touches, in its own transaction.
RSpec.describe "A board edit and the open flags", type: :model do
  let(:game) { Game.start!(host: host_account, power: "germany").game }
  let!(:france) { game.take_seat!("france").first }
  let!(:england) { game.take_seat!("england").first }

  def add(power = "france", province = "bur") = { "action" => "unit_added", "power" => power, "type" => "army", "province" => province, "coast" => nil }

  it "ends the flag as an edit, at the edit record's time, when a unit of its power is added (AC-4.1)" do
    flag = game.flag_board!(france, 1, "x")

    row = game.edit_position!(1, add)

    expect(flag.reload).to have_attributes(cleared_by: "edit", cleared_at: row.created_at)
  end

  it "ends it when a unit of the power is moved and when one is removed (AC-4.1)" do
    moved = game.flag_board!(france, 1, nil)
    game.edit_position!(1, { "action" => "unit_moved", "from" => "par", "to" => "bur", "to_coast" => nil })
    expect(moved.reload.cleared_by).to eq("edit")

    removed = game.flag_board!(france, 1, nil)
    game.edit_position!(1, { "action" => "unit_removed", "province" => "mar" })
    expect(removed.reload.cleared_by).to eq("edit")
  end

  it "ends both flags when a center changes from one power to another, and only the old owner's when it is set to nobody (AC-4.2)" do
    game.edit_position!(1, { "action" => "owner_set", "center" => "bel", "to" => "england" })
    france_flag = game.flag_board!(france, 1, nil)
    england_flag = game.flag_board!(england, 1, nil)

    game.edit_position!(1, { "action" => "owner_set", "center" => "bel", "to" => "france" })
    expect([ france_flag.reload.cleared_by, england_flag.reload.cleared_by ]).to eq(%w[edit edit])

    again = game.flag_board!(france, 1, nil)
    other = game.flag_board!(england, 1, nil)
    game.edit_position!(1, { "action" => "owner_set", "center" => "bel", "to" => nil })
    expect(again.reload.cleared_by).to eq("edit")
    expect(other.reload.cleared_at).to be_nil
  end

  it "leaves the flag open for an edit of another power, and for a season and year edit (AC-4.3)" do
    flag = game.flag_board!(france, 1, nil)

    game.edit_position!(1, add("england", "wal"))
    game.edit_position!(1, { "action" => "date_set", "to_season" => "fall", "to_year" => 1901 })

    expect(flag.reload.cleared_at).to be_nil
  end

  it "leaves the flag open for an edit that is refused or changes nothing (AC-4.4)" do
    flag = game.flag_board!(france, 1, nil)

    expect { game.edit_position!(1, add("france", "par")) }.to raise_error(RulesEngine::EditRefused) # Paris already holds a unit
    expect { game.edit_position!(1, { "action" => "owner_set", "center" => "par", "to" => "france" }) }.to raise_error(RulesEngine::EditRefused) # already so

    expect(flag.reload.cleared_at).to be_nil
  end

  it "rolls the ending back with the edit when the edit fails after it (AC-4.5)" do
    flag = game.flag_board!(france, 1, nil)
    before = game.current_phase.position.to_h
    allow_any_instance_of(Seat).to receive(:clear_orders!).and_raise(ActiveRecord::StatementInvalid) # rubocop:disable RSpec/AnyInstance

    expect { game.edit_position!(1, add) }.to raise_error(ActiveRecord::StatementInvalid)

    expect(flag.reload.cleared_at).to be_nil
    expect(game.current_phase.reload.position.to_h).to eq(before)
    expect(PositionEdit.count).to eq(0)
  end

  it "does not change what the edit does to saved orders or the status stream (AC-4.6)" do
    phase = game.current_phase
    france.save_orders!(phase, { "par" => JSON.generate("format" => 1, "type" => "hold", "power" => "france", "at" => "par") }, submit: true)
    flag = game.flag_board!(france, 1, nil)
    expect(france.submitted?(phase)).to be(true)
    expect(game).to receive(:broadcast_seat_status).once

    game.edit_position!(1, add) # a unit moved: every seat's orders and submission go, as without a flag

    expect(france.orders_for(phase)).to be_empty
    expect(france.submitted?(phase)).to be(false)
    expect(flag.reload.cleared_by).to eq("edit")
    expect(PositionEdit.sole.clears_orders?).to be(true)
  end

  it "keeps the saved orders for an owner edit in a movement phase, with a flag ended (AC-4.6)" do
    phase = game.current_phase
    france.save_orders!(phase, { "par" => JSON.generate("format" => 1, "type" => "hold", "power" => "france", "at" => "par") }, submit: true)
    flag = game.flag_board!(france, 1, nil)

    game.edit_position!(1, { "action" => "owner_set", "center" => "bel", "to" => "france" })

    expect(flag.reload.cleared_by).to eq("edit")
    expect(france.orders_for(phase)).not_to be_empty
    expect(france.submitted?(phase)).to be(true)
  end

  it "takes a new flag after an ending and leaves the old row unchanged (AC-4.7)" do
    old = game.flag_board!(france, 1, "old")
    game.edit_position!(1, add)
    ended = old.reload.attributes

    fresh = game.flag_board!(france, 1, "new")

    expect(fresh).not_to eq(old)
    expect(old.reload.attributes).to eq(ended)
  end

  it "answers the powers an edit touches (D5)" do
    expect(PositionEdit.new(detail: { "action" => "unit_added", "power" => "france", "type" => "army", "province" => "bur", "coast" => nil }).powers).to eq([ "france" ])
    expect(PositionEdit.new(detail: { "action" => "owner_set", "center" => "bel", "from" => "england", "to" => nil }).powers).to eq([ "england" ])
    expect(PositionEdit.new(detail: { "action" => "date_set", "from_season" => "spring", "from_year" => 1901, "to_season" => "fall", "to_year" => 1901 }).powers).to eq([])
  end
end
