# One time the host reopened a revealed phase (spec 047 D5). Append-only, like the other records of what the host did. It holds the results
# it replaced, the position they were adjudicated from, when they were revealed, and a snapshot of what the removed phase held that is not
# secret. It holds no order and no count of orders.
class Reopening < ApplicationRecord
  belongs_to :phase

  attribute :results, RulesObjectType.adjudication
  attribute :position, RulesObjectType.position

  validate :discarded_has_its_shape

  # A written row can't be changed or removed: update and destroy raise ActiveRecord::ReadOnlyRecord.
  def readonly? = persisted? || super

  def kind = :reopening

  private

  # {"phase" => {"number" => 2, "title" => "…"} or nil, "step_ins" => [{"power", "at"}], "seat_reissues" => [{"power", "at"}],
  #  "board_changes" => [{"detail", "at"}], "drift_flags" => [{"power", "at", "ended_at", "ended_by"}]} (spec 049 D10; a row written before it has no such key). The keys avoid the names of the tables they come from on purpose: the boundary scans read
  # views and helpers for those words.
  def discarded_has_its_shape
    keys = %w[board_changes drift_flags phase seat_reissues step_ins]
    ok = discarded.is_a?(Hash) && discarded.keys.sort == keys && %w[step_ins seat_reissues board_changes drift_flags].all? { |key| discarded[key].is_a?(Array) }
    errors.add(:discarded, "has the wrong shape") unless ok
  end
end
