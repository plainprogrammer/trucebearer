# One "This doesn't match the table" flag from a seat (spec 049 D9). Append-only but for one ending: cleared_at and cleared_by, set once.
class CreateBoardFlags < ActiveRecord::Migration[8.1]
  def change
    create_table :board_flags do |t|
      t.references :phase, null: false, foreign_key: true
      t.references :seat, null: false, foreign_key: true
      t.string :note, limit: 140
      t.datetime :cleared_at
      t.string :cleared_by
      t.datetime :created_at, null: false
      t.check_constraint "(cleared_at IS NULL) = (cleared_by IS NULL)", name: "board_flags_whole_ending"
      t.check_constraint "cleared_by IS NULL OR cleared_by IN ('edit', 'dismissed')", name: "board_flags_known_ending"
      t.check_constraint "note IS NULL OR length(note) <= 140", name: "board_flags_note_is_one_short_line"
      t.index %i[seat_id phase_id], unique: true, where: "cleared_at IS NULL", name: "index_board_flags_one_open"
    end
  end
end
