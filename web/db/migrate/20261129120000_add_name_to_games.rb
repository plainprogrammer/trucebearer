# Spec 121: an optional name for a game. Null means no name; the table refuses an empty or over-long one (D1).
class AddNameToGames < ActiveRecord::Migration[8.1]
  def change
    add_column :games, :name, :string
    add_check_constraint :games, "name IS NULL OR length(name) BETWEEN 1 AND 40", name: "games_name_is_none_or_1_to_40"
  end
end
