# What a seat page says is asked now: one state, read from the seat's own duties and count and the seven statuses
# the status list draws, the seat's own submission among them. It reads no order.
TurnBlock = Data.define(:state, :order_kind, :ordered, :total) do
  # One state, chosen in this order: the host's table is waiting; nothing to order; this seat is the last one waited for (and
  # another has submitted, so "everyone else" is true); not submitted; submitted with nobody waited for; submitted.
  def self.for_seat(power:, duties:, ordered:, statuses:, host:)
    own = statuses.find { |status| status.power == power }
    others = statuses - [ own ]
    state =
      if host && table_waiting?(statuses) then :table_waiting
      elsif duties.idle? then :idle
      elsif own.waited? && others.none?(&:waited?) && others.any? { |status| status.submitted && !status.idle } then :last
      elsif !own.submitted then :turn
      elsif table_waiting?(statuses) then :all_in
      else :waiting
      end
    new(state: state, order_kind: duties.order_kind, ordered: ordered, total: duties.total)
  end

  def self.still_filling?(statuses) = false

  # No row reads "Not submitted".
  def self.table_waiting?(statuses) = statuses.none?(&:waited?)
end
