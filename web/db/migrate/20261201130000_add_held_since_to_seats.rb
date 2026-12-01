class AddHeldSinceToSeats < ActiveRecord::Migration[8.1]
  def up
    change_column_null :seats, :token_digest, true
    add_column :seats, :held_since, :datetime
    execute "UPDATE seats SET held_since = created_at" # every existing seat was joined or started when it was made
    add_check_constraint :seats, "(token_digest IS NULL) = (held_since IS NULL)", name: "seats_token_with_held_since"
  end

  def down
    remove_check_constraint :seats, name: "seats_token_with_held_since"
    unheld = "(SELECT id FROM seats WHERE token_digest IS NULL)" # an unheld seat has no token to keep; its dependents go first (foreign keys)
    %w[step_ins reissues saved_orders submissions].each { |table| execute "DELETE FROM #{table} WHERE seat_id IN #{unheld}" }
    execute "DELETE FROM seats WHERE token_digest IS NULL"
    remove_column :seats, :held_since
    change_column_null :seats, :token_digest, false
  end
end
