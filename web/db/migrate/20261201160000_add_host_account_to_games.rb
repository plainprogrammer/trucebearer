# A game's host becomes an account (spec 043 D1). A playtest game keeps its host token digest until someone claims it, so a game
# has exactly one of the two. It can be rolled back only while every game still has a digest: once a game has none, making the
# column NOT NULL again would fail, so `down` refuses with an IrreversibleMigration instead of half-undoing it.
class AddHostAccountToGames < ActiveRecord::Migration[8.1]
  def up
    add_reference :games, :host_account, type: :integer, foreign_key: { to_table: :accounts }, null: true, index: true
    change_column_null :games, :host_token_digest, true
    add_check_constraint :games, "(host_account_id IS NULL) != (host_token_digest IS NULL)", name: "games_have_one_host_or_one_link"
  end

  def down
    # A plain SQL count, so the migration does not depend on the Game model.
    if select_value("SELECT COUNT(*) FROM games WHERE host_token_digest IS NULL").to_i.positive?
      raise ActiveRecord::IrreversibleMigration, "a game has no host token digest; assign or remove it before rolling back"
    end

    remove_check_constraint :games, name: "games_have_one_host_or_one_link"
    change_column_null :games, :host_token_digest, false
    remove_reference :games, :host_account, foreign_key: { to_table: :accounts }, index: true
  end
end
