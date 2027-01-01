# The words of the turn block, one state each (docs/behavior/orders.md, "The turn block").
module TurnBlockHelper
  # What each kind of order asks, and the word for a counted one.
  ASKS = {
    movement: [ "Order your units, then submit.", "ordered" ],
    retreat: [ "Order your dislodged units, then submit.", "ordered" ],
    build: [ "Choose your builds, then submit.", "chosen" ],
    disband: [ "Choose your disbands, then submit.", "chosen" ]
  }.freeze

  JOINED_ARE_IN = "Everyone who has joined has submitted."

  # block: a TurnBlock for the viewer's own seat. host: the viewer also runs the game.
  def seat_turn_words(block, duties:, game:, phase:, host:)
    orders_path = game_seat_orders_path(game.public_id, phase.number)

    case block.state
    when :table_waiting, :table_filling then table_waiting_words(game, duties, orders_path, filling: block.state == :table_filling)
    when :joined_in then turn_words("Orders submitted", [ "#{JOINED_ARE_IN} Waiting for the host to reveal." ], change_orders(orders_path))
    when :idle then turn_words("Nothing to order", [ *duty_reasons(duties), "Wait for the host to reveal." ])
    when :turn then turn_words("Your turn to order", [ ask_line(block) ], enter_orders(orders_path))
    when :last then turn_words(host ? "The table is waiting for your orders" : "Everyone else has submitted", [ ask_line(block) ], enter_orders(orders_path))
    when :waiting then turn_words("Orders submitted", [ waiting_line ], change_orders(orders_path))
    when :all_in then turn_words("Everyone has submitted", [ "Waiting for the host to reveal." ], change_orders(orders_path))
    end
  end

  # The host page's signal, for when no one is left to submit. phase: the open phase, whose reveal the button opens.
  # statuses: the seven the page lists.
  def host_turn_words(game:, phase:, statuses:)
    heading, line = host_heading_and_line(TurnBlock.still_filling?(statuses), "No one is left to submit.")
    turn_words(heading, [ line ], { label: "Review and reveal", path: game_reveal_path(game.public_id, phase.number), secondary: false })
  end

  # A results page's way back, for a game with a phase open. The page is not live, so this names the phase open when it loaded.
  def open_phase_words(game:, phase:)
    turn_words("#{phase.title} is open", [], { label: "Go to your seat", path: game_path(game.public_id), secondary: false })
  end

  private

  def turn_words(heading, lines, action = nil) = { heading: heading, lines: lines, action: action }

  def enter_orders(path) = { label: "Enter orders", path: path, secondary: false }

  def change_orders(path) = { label: "Change orders", path: path, secondary: true }

  def ask_line(block)
    ask, counted = ASKS.fetch(block.order_kind)
    "#{ask} #{block.ordered} of #{block.total} #{counted}."
  end

  def waiting_line
    safe_join([ "Waiting for the others. You can change your orders until the host reveals. ",
                link_to("See who has submitted.", "#who-has-submitted") ])
  end

  # A host with nothing to order still reads why; one with orders gets a link back to them.
  def table_waiting_words(game, duties, orders_path, filling:)
    heading, line = host_heading_and_line(filling, "No one is left to submit. Reveal when you're ready.")
    lines = duties.idle? ? [ *duty_reasons(duties), line ] : [ safe_join([ line, " ", link_to("Change your own orders", orders_path) ]) ]
    turn_words(heading, lines, { label: "Go to host controls", path: game_host_path(game.public_id), secondary: false })
  end

  # What a host with no one left to wait for reads, on both pages. While the table is still filling, that is who has not joined
  # and what a reveal would do; otherwise the page's own sentence.
  def host_heading_and_line(filling, otherwise)
    return [ "Not everyone has joined", "#{JOINED_ARE_IN} If you reveal now, the first turn plays without the rest." ] if filling

    [ "The table is waiting for you", otherwise ]
  end
end
