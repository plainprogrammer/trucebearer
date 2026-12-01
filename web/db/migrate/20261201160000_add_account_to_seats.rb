class AddAccountToSeats < ActiveRecord::Migration[8.1]
  # A claim ties a guest seat to an account as a second way in (spec 044 D1). One account holds at most one seat of a game (D8): the
  # partial unique index is the rule, and the claim maps its violation to a refusal.
  def change
    add_reference :seats, :account, foreign_key: true, null: true
    add_index :seats, %i[game_id account_id], unique: true, where: "account_id IS NOT NULL", name: "index_seats_one_account_per_game"
  end
end
