# A game may be left with no host once an account can be deleted, and a running one may be handed to one of its players
# (docs/behavior/access.md, "Deleting an account").
class AllowHostlessGamesAndRecordHandovers < ActiveRecord::Migration[8.1]
  def up
    remove_check_constraint :games, name: "games_have_one_host_or_one_link"
    add_check_constraint :games, "host_account_id IS NULL OR host_token_digest IS NULL", name: "games_have_no_link_beside_a_host"
    execute "UPDATE games SET host_token_digest = NULL WHERE host_token_digest LIKE 'void-%'" # what a rollback left
    add_column :games, :host_by_handover, :boolean, null: false, default: false

    create_table :handovers do |t|
      t.references :seat, type: :integer, null: false, foreign_key: true
      t.datetime :created_at, null: false
    end
  end

  # The old check wants a link on every game with no host. No token can match one beginning "void-": a real digest is hex.
  def down
    remove_check_constraint :games, name: "games_have_no_link_beside_a_host"
    execute "UPDATE games SET host_token_digest = 'void-' || lower(hex(randomblob(32))) WHERE host_account_id IS NULL AND host_token_digest IS NULL"
    add_check_constraint :games, "(host_account_id IS NULL) != (host_token_digest IS NULL)", name: "games_have_one_host_or_one_link"
    drop_table :handovers
    remove_column :games, :host_by_handover
  end
end
