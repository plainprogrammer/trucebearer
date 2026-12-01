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
end
