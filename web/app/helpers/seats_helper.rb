module SeatsHelper
  # The callout's state for a seat page (spec 044 D3). "Held by another account" wins over "holds another seat here" when both are true.
  def callout_state(seat)
    return :held_by_you if signed_in? && seat.account_id == Current.account.id
    return :held_by_other if seat.claimed?
    return :offer_signed_out unless signed_in?
    return :holds_other if seat.other_seat_of(Current.account)

    :offer_signed_in
  end

  # The power the account holds instead, for the fifth state's sentence.
  def callout_other_power(seat)
    other = signed_in? && seat.other_seat_of(Current.account)
    other && power_name(other.power)
  end

  # A game's name or, with none, "Started <date>", as plain text (spec 044 D15; the home page's card says the same, spec 121 D3).
  def seat_game_title(game) = game.name || "Started #{game.created_at.in_time_zone(table_zone).strftime('%-d %b %Y')}"
end
