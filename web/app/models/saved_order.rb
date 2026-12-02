# One order a seat has saved for one of its units in one phase. Only Seat and Phase use this model, and
# nothing may list every seat's saved orders before the reveal (docs/behavior/secrecy.md, "Order secrecy", checked by a source scan).
class SavedOrder < ApplicationRecord
  self.filter_attributes += [ :content ]

  belongs_to :phase
  belongs_to :seat

  attribute :content, RulesObjectType.order

  # An order can't be written or removed once its phase is revealed. The check reads the database, so
  # a phase object loaded before the reveal doesn't fool it.
  validate { errors.add(:phase, "is no longer open") unless Phase.open?(phase_id) }
  before_destroy { throw :abort unless Phase.open?(phase_id) }
end
