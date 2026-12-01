# One time the host declared the game a draw (spec 050 D5, D6). Append-only. It holds what the removed phase held that is not secret and its
# position, never an order, a count of orders or a token. A draw is withdrawn when its phase has more reopenings than it had then.
class Draw < ApplicationRecord
  belongs_to :phase

  attribute :position, RulesObjectType.position
  attr_writer :reopenings_now # set by Game when it loads a game's draws, so the history asks no query for each

  validate :discarded_has_its_shape

  # A written row can't be changed or removed: update and destroy raise ActiveRecord::ReadOnlyRecord.
  def readonly? = persisted? || super

  def kind = :draw
  def host_only? = false

  def withdrawn? = (@reopenings_now || phase.reopenings.count) > reopenings_before
  def rank = (2 * reopenings_before) + 1 # at one instant a draw sorts just before its phase's next reopening (spec 050 D4)

  private

  # The snapshot's shape is the reopening's (Reopening::DISCARDED_KEYS, one list for both), so a record that gains a key (board drift, #49) changes it once.
  def discarded_has_its_shape
    ok = discarded.is_a?(Hash) && discarded.keys.sort == Reopening::DISCARDED_KEYS && Reopening::DISCARDED_LISTS.all? { |key| discarded[key].is_a?(Array) }
    errors.add(:discarded, "has the wrong shape") unless ok
  end
end
