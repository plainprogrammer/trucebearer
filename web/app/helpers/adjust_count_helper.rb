# The count of an adjustment phase: "Build 2" or "Disband 1" and how many are chosen (spec 046 D14). The helper picks the kind and the
# number from the seat's duties; the partial is the only writer of the class.
module AdjustCountHelper
  # Nothing outside an adjustment phase, and nothing when no build and no disband is due.
  def adjust_count(duties, chosen)
    return unless duties.kind == :adjustment

    kind = duties.order_kind
    render("seat_orders/adjust_count", kind: kind.to_s, due: kind == :build ? duties.builds_due : duties.disbands_due, chosen: chosen)
  end
end
