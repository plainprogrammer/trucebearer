# A game's host becomes an account (spec 043 D1). A playtest game keeps its host token digest until someone claims it, so a game
# has exactly one of the two. Not reversible once a game has no digest: making the column NOT NULL again would fail, so there is
# no `down`.
class AddHostAccountToGames < ActiveRecord::Migration[8.1]
  def change
    add_reference :games, :host_account, type: :integer, foreign_key: { to_table: :accounts }, null: true, index: true
    change_column_null :games, :host_token_digest, true
    add_check_constraint :games, "(host_account_id IS NULL) != (host_token_digest IS NULL)", name: "games_have_one_host_or_one_link"
  end
end
