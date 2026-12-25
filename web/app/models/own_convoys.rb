# Where the seat's own saved orders, adjudicated alone, carry out or bounce a move, in a movement phase where one of them is
# a convoy. Every other unit holds, so no other seat's order can show (docs/behavior/secrecy.md, "Order secrecy"). The order
# list asks it only about a move that needs a convoy.
module OwnConvoys
  # orders: the acting seat's orders for the phase, province to order. It costs one adjudication, and none without a convoy.
  # A move with no route, or one that is void, is left out.
  def self.provinces(position, orders)
    return Set.new unless position.phase == :movement && orders.each_value.any? { |order| order.to_h["type"] == "convoy" }

    outcomes = RulesEngine.adjudicate(position, orders.values).to_h["outcomes"]
    carried = outcomes.select do |outcome|
      outcome["submitted"] && outcome["order"]["type"] == "move" && %w[bounced succeeded].include?(outcome["result"])
    end
    carried.to_set { |outcome| outcome["order"]["at"] }
  end
end
