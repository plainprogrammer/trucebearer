class AddRetiredAtToGames < ActiveRecord::Migration[8.1]
  def change
    add_column :games, :retired_at, :datetime # null until the host retires the game
  end
end
