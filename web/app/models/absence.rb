# What a revealed phase says about civil disorder and the host (spec 048 D1, D2, D6, D8). It is read when a page is drawn, from the stored
# starting position and result, the seats and who submitted; nothing about absence is stored. PhaseResults stays hash-only (spec 025 FR-1).
class Absence
  # kind is :nobody, :silent or :host; defaults is :held, :disbanded, :builds or :disbands (nil for :host); count is the builds or disbands due.
  Note = Data.define(:power, :kind, :defaults, :count)

  def initialize(phase)
    raise ArgumentError, "absence is read for a revealed phase" if phase.open?

    @phase = phase
  end

  def note_for(power) = notes[power.to_s]

  # A note for each power that was absent in the result or that the host ordered, keyed by power id.
  def notes = @notes ||= build

  private

  def build
    duties = Duties.for_all(@phase.position)
    seats = @phase.game.seats.index_by(&:power)
    done = @phase.submitted_seat_ids
    sent = @phase.adjudication.to_h["outcomes"].select { |outcome| outcome["submitted"] }.to_set { |outcome| outcome.dig("order", "power") }
    RulesEngine.powers.each_with_object({}) do |power, notes|
      id = power.id.to_s
      seat = seats[id]
      held = !seat&.held_since.nil? && seat.held_since <= @phase.revealed_at
      ordered = (!seat.nil? && done.include?(seat.id)) || sent.include?(id)
      if ordered
        notes[id] = Note.new(id, :host, nil, nil) unless held
      elsif duties.fetch(id).expected?
        notes[id] = default_note(id, held ? :silent : :nobody, duties.fetch(id))
      end
    end
  end

  def default_note(id, kind, duties)
    case duties.kind
    when :movement then Note.new(id, kind, :held, nil)
    when :retreat then Note.new(id, kind, :disbanded, nil)
    else
      duties.builds_due.positive? ? Note.new(id, kind, :builds, duties.builds_due) : Note.new(id, kind, :disbands, duties.disbands_due)
    end
  end
end
