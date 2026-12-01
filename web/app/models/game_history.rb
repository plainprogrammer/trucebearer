# What one viewer reads on the history page (spec 050 D1, D2, D4). It selects from Game#history_entries and reads the revealed phases once for the timeline; it asks nothing per phase or per entry.
class GameHistory
  Item = Data.define(:phase, :entries)

  def initialize(game, host:)
    @game = game
    @host = host
  end

  attr_reader :game

  def host? = @host

  # The draw that stands, shown first, outside any phase (D4), or nil.
  def standing_draw = @standing_draw ||= game.draw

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

  def empty? = timeline.empty? && open_block.empty? && standing_draw.nil?

  private

  # `Game#draw` and `Game#history_entries` each load the draws, so the standing draw is matched by id, never by identity (AC-4.13 proves it is listed once).
  def standing?(entry) = entry.kind == :draw && entry.id == standing_draw&.id
end
