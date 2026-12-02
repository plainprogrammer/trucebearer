# The words and the groups of the notes in a phase's results (docs/behavior/results-and-history.md, "Results").
module AbsenceHelper
  # One Absence for a phase's results, read once per page.
  def absence_for(results) = (@absences ||= {})[results.phase.id] ||= Absence.new(results.phase)

  # The note's sentences, exactly as docs/behavior/results-and-history.md, "Results" gives them.
  def absence_sentences(note)
    return [ "Entered by the host." ] if note.kind == :host

    who = note.kind == :nobody ? "Nobody held #{power_name(note.power)}." : "#{power_name(note.power)} sent no orders."
    what = case note.defaults
    when :held then "its units held."
    when :disbanded then "its dislodged units were disbanded."
    when :builds then "it was owed #{pluralized(note.count, 'build')}, and none were made."
    else "it owed #{pluralized(note.count, 'disband')}, and the engine chose which units to remove."
    end
    [ who, "Civil disorder: #{what}" ]
  end

  # The groups a results section draws: those with rows, and an empty group for a power with a note and no rows (an absent power owed
  # builds). Gem order throughout; in the host's reading view the groups that hold a dislodged unit come first, the rest keeping that order.
  def groups_with_notes(results, absence, reading:)
    by_power = results.groups.index_by(&:power)
    all = RulesEngine.powers.map { |power| power.id.to_s }.filter_map do |id|
      by_power[id] || (PhaseResults::Group.new(power: id, rows: []) if absence&.note_for(id))
    end
    reading ? PhaseResults.reading_order(all) : all
  end

  private

  def pluralized(count, word) = count == 1 ? "1 #{word}" : "#{count} #{word}s"
end
