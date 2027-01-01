# One time a running game was handed to one of its players, whose seat this names. The latest of a game's rows says which
# seat is the host's own. It holds no account and no name, and no phase, so a reopening or a draw that removes one keeps it.
class Handover < ApplicationRecord
  belongs_to :seat

  # The records of a game, read through its seats.
  #
  # @param game_id [Integer] a game's id
  # @return [ActiveRecord::Relation<Handover>]
  def self.of_game(game_id) = joins(:seat).where(seats: { game_id: game_id })

  # When the game was last handed over.
  #
  # @param game_id [Integer] a game's id
  # @return [Time, nil] nil for a game that never was
  def self.latest_at(game_id) = of_game(game_id).maximum(:created_at)

  # A written row can't be changed or removed: update and destroy raise ActiveRecord::ReadOnlyRecord.
  def readonly? = persisted? || super
end
