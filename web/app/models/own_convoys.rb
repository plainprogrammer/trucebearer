# Where the seat's own saved orders, adjudicated alone, carry out or bounce a move, in a movement phase where one of them is
# a convoy. Every other unit holds, so no other seat's order can show (docs/behavior/secrecy.md, "Order secrecy"). The order
# list asks it only about a move that needs a convoy.
module OwnConvoys
  # orders: the acting seat's orders for the phase, province to order.
  def self.provinces(position, orders) = Set.new
end
