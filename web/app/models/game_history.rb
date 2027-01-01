# What one viewer reads on the history page. It selects from Game#history_entries and reads the revealed phases once for the timeline; it asks nothing per phase or per entry.
class GameHistory
  Item = Data.define(:phase, :entries)

  def initialize(game, host:)
    @game = game
    @host = host
  end

  attr_reader :game

  def host? = @host

  # The draw that stands, shown first, outside any phase, or nil.
  def standing_draw = @standing_draw ||= game.draw

  # Who took over as host, for every viewer, oldest first. Outside any phase.
  def handovers = @handovers ||= game.handover_entries

  # The entries a viewer may see. The reveals are the timeline's rows, not events; a seat sees no host-only entry and nothing of an open phase;
  # the standing draw is shown above, not under a phase.
  def entries
    @entries ||= game.history_entries.reject do |entry|
      entry.kind == :reveal || standing?(entry) || (entry.host_only? && !host?) || (!host? && entry.phase.open?)
    end
  end

  # The host's block of the open phase: its own events and, when it was reopened, that reopening's row and any withdrawn draw of it.
  def open_block = @open_block ||= host? ? entries.select { |entry| entry.phase.open? } : []

  # The revealed phases, newest first, each with its events oldest first.
  def timeline
    @timeline ||= begin
      by_phase = entries.reject { |entry| entry.phase.open? }.group_by { |entry| entry.phase.id }
      game.history.reorder(number: :desc).map { |phase| Item.new(phase: phase, entries: by_phase.fetch(phase.id, [])) }
    end
  end

  # A seat's block of the phase a retired game will never reveal again after reopening it: the record that was public until the reopening took
  # it back (docs/behavior/secrecy.md, "A retired game"). That is every reopening and draw of it, and what was done in it before the latest
  # reveal a reopening replaced. Empty for the host, whose own block holds everything, while the game goes on, and for a phase never reopened.
  def reopened_block
    @reopened_block ||= host? || !game.retired? ? [] : public_record(game.history_entries.select { |entry| entry.phase.open? && !entry.host_only? })
  end

  def empty? = timeline.empty? && open_block.empty? && reopened_block.empty? && standing_draw.nil?

  private

  def public_record(entries)
    replaced_at = entries.filter_map { |entry| entry.revealed_at if entry.kind == :reopening }.max
    return [] unless replaced_at

    entries.filter_map do |entry|
      next entry if %i[reopening draw].include?(entry.kind)
      next unless entry.created_at < replaced_at

      # A flag left open can be ended after a reopening: it reads as it stood at that reveal.
      entry.kind == :board_flag ? entry.with(as_of: replaced_at) : entry
    end
  end

  # `Game#draw` and `Game#history_entries` each load the draws, so the standing draw is matched by id, never by identity (a spec proves it is listed once).
  def standing?(entry) = entry.kind == :draw && entry.id == standing_draw&.id
end
