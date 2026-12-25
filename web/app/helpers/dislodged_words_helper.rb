# The sentences about a dislodged unit: the line for one with nowhere to retreat, and the host's banner over a result. A unit is
# worded once for both, and the sentences are built safe because a province's abbreviation can be markup.
module DislodgedWordsHelper
  # "army in VIE": the unit as these sentences name it.
  def unit_in_sentence(type, province, coast) = "#{type} in #{province.to_s.upcase}"

  # banner: a PhaseResults::Banner.
  def dislodged_banner_words(banner)
    safe_join([ "#{power_name(banner.power)}'s ", unit_in_sentence(banner.unit_type, banner.province, banner.coast),
                " was dislodged. It retreats or disbands in the next phase." ])
  end

  def disband_note(unit)
    safe_join([ "Your ", unit_in_sentence(unit.type, unit.location.province, unit.location.coast),
                " has nowhere to retreat, so it will be disbanded." ])
  end

  # One line for each dislodged unit of the power that has nowhere to retreat.
  def disband_notes(duties) = duties.disband_only_units.map { |unit| disband_note(unit) }

  # Why the seat has nothing to order, one sentence a line. A retreating power whose units are all stuck has its lines for reasons.
  def duty_reasons(duties) = duties.idle? && duties.reasons.empty? ? disband_notes(duties) : duties.reasons
end
