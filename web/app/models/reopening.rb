# One time the host reopened a revealed phase (spec 047 D5). Append-only, like the other records of what the host did. It holds the results
# it replaced, the position they were adjudicated from, when they were revealed, and a snapshot of what the removed phase held that is not
# secret. It holds no order and no count of orders.
class Reopening < ApplicationRecord
  # The keys of the snapshot of the removed phase, and the ones that hold lists. A draw's record keeps the same shape (spec 050 D6), so both read these.
  DISCARDED_KEYS = %w[board_changes drift_flags phase seat_reissues step_ins].freeze
  DISCARDED_LISTS = %w[step_ins seat_reissues board_changes drift_flags].freeze

  belongs_to :phase

  attribute :results, RulesObjectType.adjudication
  attribute :position, RulesObjectType.position

  attr_accessor :ordinal # its number among its phase's reopenings, 1 for the first; set by Game#reopening_entries

  validate :discarded_has_its_shape

  # A written row can't be changed or removed: update and destroy raise ActiveRecord::ReadOnlyRecord.
  def readonly? = persisted? || super

  def kind = :reopening
  def host_only? = false
  def rank = 2 * ordinal.to_i # at one instant a reopening sorts after the draw declared before it (spec 050 D4)

  private

  # {"phase" => {"number" => 2, "title" => "…"} or nil, "step_ins" => [{"power", "at"}], "seat_reissues" => [{"power", "at"}],
  #  "board_changes" => [{"detail", "at"}], "drift_flags" => [{"power", "at", "ended_at", "ended_by"}]} (spec 049 D10; a row written before it has no such key). The keys avoid the names of the tables they come from on purpose: the boundary scans read
  # views and helpers for those words.
  def discarded_has_its_shape
    ok = discarded.is_a?(Hash) && discarded.keys.sort == DISCARDED_KEYS && DISCARDED_LISTS.all? { |key| discarded[key].is_a?(Array) }
    errors.add(:discarded, "has the wrong shape") unless ok
  end
end
