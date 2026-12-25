# What one power has to do in one position, read from the position and the power alone. It reads no order and no
# submission, stores nothing, and reaches the rules only through RulesEngine. A movement-phase power is never idle (it is
# waited for); a retreat or adjustment power with nothing it could order is.
class Duties
  attr_reader :kind, :power

  def self.for(position, power) = new(position, power.to_s, RulesEngine.adjustment_counts(position))

  # The seven powers, keyed by power id in the gem's order, from one call for the adjustment counts.
  def self.for_all(position)
    counts = RulesEngine.adjustment_counts(position)
    RulesEngine.powers.to_h { |power| [ power.id.to_s, new(position, power.id.to_s, counts) ] }
  end

  # The provinces of the dislodged units, of any power, that have nowhere to retreat: the units the seat page says will be
  # disbanded. Empty outside a retreat position, which costs no work.
  def self.stranded_provinces(position)
    return Set.new unless position.phase == :retreat

    for_all(position).values.flat_map(&:disband_only_units).to_set { |unit| unit.location.province.to_s }
  end

  def initialize(position, power, counts)
    @position = position
    @power = power
    @kind = position.phase
    @count = counts.find { |count| count.power == power }
  end

  # The units the seat can open a picker for: its units in a movement phase; the dislodged units that have a retreat among their
  # legal orders (the disband comes first, so "more than one" means an option exists); its units when it has a disband due.
  def orderable_units
    @orderable_units ||= case kind
    when :movement then own_units
    when :retreat then dislodged.select { |unit| RulesEngine.legal_orders(@position, unit).size > 1 }
    when :adjustment then disbands_due.positive? ? own_units : []
    else []
    end
  end

  # The power's own dislodged units, for the seat page's board list; empty outside a retreat phase.
  def dislodged_units = kind == :retreat ? dislodged : []

  # Dislodged units whose only legal order is the disband.
  def disband_only_units = kind == :retreat ? dislodged - orderable_units : []

  # What the seat's rows are about: :movement, :retreat, or in an adjustment phase :build when builds are due, else :disband.
  def order_kind
    return kind unless kind == :adjustment

    builds_due.positive? ? :build : :disband
  end

  def something_to_order? = orderable_units.any? || build_provinces.any?

  def idle? = kind != :movement && !something_to_order?

  # A power the results can say was in civil disorder when it sent nothing: a movement power needs a unit, any other has
  # something to order.
  def expected? = kind == :movement ? own_units.any? : something_to_order?

  def builds_due = @count&.builds.to_i

  def disbands_due = @count&.disbands.to_i

  # The home centers a build can go on, as province ids: what the gem lists, and only when builds are due in an adjustment phase.
  def build_provinces
    @build_provinces ||= if kind == :adjustment && builds_due.positive?
      RulesEngine.legal_builds(@position, @power).map { |build| build.to_h["at"] }.uniq.sort
    else
      []
    end
  end

  # How many orders the seat can usefully give: the units it can order, or in an adjustment phase the builds it can place or the
  # disbands it owes.
  def total
    return orderable_units.size unless kind == :adjustment

    builds_due.positive? ? [ builds_due, build_provinces.size ].min : disbands_due
  end

  # The provinces a saved order is counted for: the home centers it can build on and the units it can order. A saved order for any other
  # province (a disband sent for a unit that has no picker) is not counted as ordered.
  def order_provinces = (build_provinces + orderable_units.map { |unit| unit.location.province.to_s }).uniq

  # Why the seat has nothing to order, one sentence a line; empty when it has something.
  def reasons
    return [] unless idle?

    case kind
    when :retreat then dislodged.empty? ? [ "None of your units was dislodged." ] : disband_notes
    when :adjustment then [ builds_due.positive? ? "You are owed #{pluralize(builds_due, 'build')}, but you have no free home center to build in." : "You have no builds or disbands due." ]
    else []
    end
  end

  # One line for each dislodged unit that has nowhere to retreat.
  def disband_notes = disband_only_units.map { |unit| "Your #{unit.type} in #{unit.location.province.to_s.upcase} has nowhere to retreat, so it will be disbanded." }

  # What to say when fewer orders than can be given are chosen in an adjustment phase, or nil. For builds the
  # comparison is with what can be built (total, capped by the free home centers), so a seat that has chosen every build it can is told
  # nothing about one it cannot make; for disbands it is with what is due.
  def shortfall(chosen)
    return nil unless kind == :adjustment

    if builds_due.positive? && chosen < total
      "You will build #{chosen} of #{total}. A build you don't order is not made."
    elsif disbands_due.positive? && chosen < disbands_due
      "You will disband #{chosen} of #{disbands_due}. The rest are made for you."
    end
  end

  private

  def own_units = @position.units.select { |unit| unit.power.to_s == power }

  def dislodged = @dislodged ||= @position.dislodged_units.map(&:unit).select { |unit| unit.power.to_s == power }

  def pluralize(count, word) = count == 1 ? "#{count} #{word}" : "#{count} #{word}s"
end
