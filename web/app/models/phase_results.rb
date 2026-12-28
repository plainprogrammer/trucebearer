# What a revealed phase looks like to a reader. It reads the stored adjudication's hash form and the phase's starting
# position's hash form, and nothing else: no gem class, no saved order, no computed outcome. So a result from any gem release draws the same.
class PhaseResults
  # coast: the coast id the unit stood on, or nil.
  UnitRef = Data.define(:type, :coast) do
    def initialize(coast: nil, **rest) = super
  end
  # changed: the row's outcome is not one of the results a reopening replaced. It defaults to false, so a row made without it is as before.
  # voided: an implied outcome whose power's own order for that unit was void. It defaults to false, as changed does.
  # supported_coast: the coast of the fleet the order supports, or nil, the default.
  Row = Data.define(:order, :power, :province, :unit, :result, :submitted, :dislodged, :changed, :voided, :supported_coast) do
    def initialize(changed: false, voided: false, supported_coast: nil, **rest) = super
  end
  Group = Data.define(:power, :rows) { def dislodged? = rows.any?(&:dislodged) }
  Banner = Data.define(:power, :unit_type, :province, :coast) do
    def initialize(coast: nil, **rest) = super
  end

  attr_reader :phase

  # replaced: a reopening's record, to draw the results it replaced and the position they were adjudicated from instead of the phase's own.
  def initialize(phase, replaced: nil)
    raise ArgumentError, "results are only for a revealed phase" if phase.open? && !replaced # replaced results were revealed once

    @phase = phase
    @replaced = replaced
    @hash = (replaced ? replaced.results : phase.adjudication).to_h
  end

  # The position the outcomes were adjudicated from: the phase's own, or for replaced results the record's.
  def position = @replaced&.position || phase.position

  def paradox? = @hash["paradox"] == true

  # The host's latest reopening of this phase, or nil. Its replaced results are what the rows are compared with. Nothing here
  # reads anything but the two results' hash forms.
  # A replaced set carries no changed marker: it is nil for it, and a phase's own results keep their memo.
  def reopening
    return @reopening if defined?(@reopening) # a phase that was never reopened is asked once, not for every row

    @reopening = @replaced ? nil : phase.reopenings.last
  end

  def reopened? = !reopening.nil?

  def changed_count = rows.count(&:changed)

  # Orders the replaced results held for a power and a province that the new results hold nothing for: a build withdrawn, say. A retreat given
  # up is not one, because the gem gives that unit an implied disband, so its row is a changed one.
  def taken_out_count = match.last.count { |outcome| !new_keys.include?(key_of(outcome)) }

  # Powers in the gem's order. Within a group, dislodged rows come first and the rest keep the order the result gives them.
  def groups
    @groups ||= begin
      by_power = rows.group_by(&:power)
      RulesEngine.powers.map { |power| power.id.to_s }.filter_map do |id|
        list = by_power[id]
        next unless list

        Group.new(power: id, rows: list.each_with_index.sort_by { |row, index| [ row.dislodged ? 0 : 1, index ] }.map(&:first))
      end
    end
  end

  # The host's reading order: groups holding a dislodged unit first.
  def reading_groups = self.class.reading_order(groups)

  # The one sort of the reading order, for any list of groups: those holding a dislodged unit first, the rest keeping the order given.
  def self.reading_order(groups) = groups.each_with_index.sort_by { |group, index| [ group.dislodged? ? 0 : 1, index ] }.map(&:first)

  # The province of the unit a support order names, from its hash form, or nil for every other order. A convoy also has a "from",
  # but the unit there is an army, which never stands on a coast.
  def self.supported_province(order_hash)
    case order_hash["type"]
    when "support_hold" then order_hash["target"]
    when "support_move" then order_hash["from"]
    end
  end

  # From the stored position's dislodged units, which is the authority for the host's warnings.
  def banners
    @hash.dig("position", "dislodged_units").map do |entry|
      unit = entry.fetch("unit")
      Banner.new(power: unit["power"], unit_type: unit["type"], province: unit.dig("location", "province"), coast: unit.dig("location", "coast"))
    end
  end

  private

  def rows
    @rows ||= @hash["outcomes"].each_with_index.map do |outcome, index|
      order = outcome["order"]
      unit = starting_units[order["at"]]
      ref = unit && unit["power"] == order["power"] ? UnitRef.new(type: unit["type"].to_sym, coast: unit.dig("location", "coast")) : nil
      supported = starting_units[self.class.supported_province(order)]
      Row.new(order: order, power: order["power"], province: order["at"], unit: ref, result: outcome["result"],
              submitted: outcome["submitted"], dislodged: outcome["dislodged"], changed: match.first[index], voided: voided?(outcome),
              supported_coast: supported&.dig("location", "coast"))
    end
  end

  # New outcomes are matched one to one against equal old ones (equal rows need equal rows). What is left over on the new side is "changed";
  # what is left over on the old side is a candidate to be "taken out". Without a reopening nothing is changed.
  def match
    @match ||= begin
      replaced = reopening
      left = (replaced ? replaced.results.to_h["outcomes"] : []).tally
      flags = @hash["outcomes"].map do |outcome|
        if !replaced then false
        elsif left[outcome].to_i.positive? then (left[outcome] -= 1) && false
        else true
        end
      end
      [ flags, left.flat_map { |outcome, count| [ outcome ] * count } ]
    end
  end

  # Whether an implied outcome stands in for its power's own void order: a hold in a movement phase, a disband in a retreat
  # phase. An adjustment removal is picked by the rules for what a power owes, so no order of the unit's explains it.
  def voided?(outcome) = !outcome["submitted"] && position_hash["phase"] != "adjustment" && void_keys.include?(key_of(outcome))

  def void_keys
    @void_keys ||= @hash["outcomes"].select { |outcome| outcome["submitted"] && outcome["result"] == "void" }.to_set { |outcome| key_of(outcome) }
  end

  def new_keys = @new_keys ||= @hash["outcomes"].to_set { |outcome| key_of(outcome) }

  def key_of(outcome) = [ outcome.dig("order", "power"), outcome.dig("order", "at") ]

  def position_hash = @position_hash ||= position.to_h

  # The unit a row is about, by province. In a retreat phase it is the dislodged unit, not the unit that took its province;
  # in a movement or an adjustment phase it is a unit on the board.
  def starting_units
    @starting_units ||= begin
      hash = position_hash
      source = hash["phase"] == "retreat" ? hash["dislodged_units"].map { |entry| entry["unit"] } : hash["units"]
      source.to_h { |unit| [ unit.dig("location", "province"), unit ] }
    end
  end
end
