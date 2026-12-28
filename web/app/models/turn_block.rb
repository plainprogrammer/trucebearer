# What a seat page says is asked now: one state, read from the seat's own duties and count and the seven statuses
# the status list draws, the seat's own submission among them. It reads no order.
TurnBlock = Data.define(:state, :order_kind, :ordered, :total) do
  def self.for_seat(power:, duties:, ordered:, statuses:, host:) = raise(NotImplementedError)

  # No row reads "Not submitted".
  def self.table_waiting?(statuses) = raise(NotImplementedError)
end
