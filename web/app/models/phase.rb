# One turn of a game. It is created with its starting position and stays open until the host reveals it.
# Season, year and phase type are read from the position, so they live in one place.
class Phase < ApplicationRecord
  belongs_to :game
  has_many :submissions, dependent: :destroy # who has submitted is the one per-seat fact the host may read
  has_many :reopenings, -> { order(:id) } # the host's reopenings of this phase, oldest first

  attribute :position, RulesObjectType.position
  attribute :adjudication, RulesObjectType.adjudication

  # A revealed phase's position is what it was adjudicated from, so it can be replayed and never changes. reveal! writes
  # with update_all, which skips this.
  validate { errors.add(:position, "can't change after the reveal") if revealed_at_in_database && position_changed? }

  # One power the reveal screen waits for: seated is whether a phone holds its seat, and stepped_in whether the host has
  # stepped into it in this phase (a time is recorded, never an order).
  Pending = Data.define(:power, :seated, :stepped_in) do
    def initialize(power:, seated:, stepped_in: false) = super
  end
  # One power's row in the status list. idle is the state "Nothing to do": it is read from the
  # position alone and is true when the power has nothing to order (Duties). absent says nobody holds the
  # power and it has not submitted; it is false whenever the power is idle or has submitted. first_turn
  # says the phase is the game's first, where an absent row reads "Not joined" and not "Absent".
  Status = Data.define(:power, :submitted, :idle, :absent, :first_turn) do
    def initialize(power:, submitted:, idle: false, absent: false, first_turn: false) = super

    # The row reads "Not submitted": the one kind of row the table is waiting for.
    def waited? = !(idle || submitted || absent)
  end

  class Revealed < StandardError; end # the phase is no longer open
  class Gone < Revealed; end # a reopening removed the phase: every `rescue Phase::Revealed` covers it too
  class Conflict < StandardError; end # the reveal's conditional write changed no row (a backstop, docs/behavior/phase-lifecycle.md, "Revealing a phase")

  # True while no reveal has been committed, read from the database and not from this object.
  def self.open?(id) = uncached { where(id: id, revealed_at: nil).exists? }

  def open? = revealed_at.nil?

  # True for the game's first phase, by its number: an edit of the board's date does not move it, and a reopening of it makes it
  # the first turn again.
  #
  # @return [Boolean]
  def first? = number == 1

  # True while the phase is open again after a reopening, and until it is revealed once more.
  def reopened? = open? && reopenings.exists?

  # The reopening with this number among the phase's reopenings, 1 for the first, or nil. The one way a controller reaches the record.
  def replaced_by(index) = index.positive? ? reopenings.to_a[index - 1] : nil

  # With reveal!, the only places that name the saved-orders model: the total for the reopening's warning, and the removal
  # of them with the phase. The names and the comments here avoid the table's name, because the boundary scan counts every match.
  def order_total = SavedOrder.where(phase_id: id).count

  def discard_orders! = SavedOrder.where(phase_id: id).destroy_all # each destroy runs the open-phase guard, which holds: this phase is open

  Reveal = Data.define(:status) # :revealed, or :already when an earlier request did it

  # The reveal. The transaction's first statement is the lock; whoever gets it second finds the phase
  # revealed and changes nothing. In one step, for a phase of any type: adjudicate the stored orders of every seat through
  # RulesEngine, ask the gem's next-phase step what follows, store the outcomes with the revealed time, and open the phase the
  # step names, unless it names a winner, in which case no phase is opened and the game is over. Any error
  # rolls all of it back. Callers rescue RulesEngine::InvalidInput.
  #
  # @param by [Integer, nil] the host's account id for a host's request, which must still host the game
  # @return [Reveal] answering `status`, :revealed or :already
  # @raise [Game::NotHost] when `by` no longer hosts the game
  # @raise [Phase::Gone] when a reopening removed the phase
  # @raise [Game::Retired] when the game has been retired
  # @raise [Conflict] when the conditional write changed no row (a backstop that only fires if the lock failed)
  # @raise [RulesEngine::InvalidInput] when the engine refuses the position or an order; everything is rolled back
  def reveal!(by: nil)
    status = transaction do
      begin
        lock!
      rescue ActiveRecord::RecordNotFound
        raise Gone # a reopening removed this phase between the request's check and this lock
      end
      Game.require_host_now!(game_id, by) # first, so an account that no longer hosts learns nothing else about the game
      raise Game::Retired if Game.retired_now?(game_id) # asked under the lock (docs/behavior/phase-lifecycle.md, "Retiring a game")
      next :already unless open?

      orders = SavedOrder.joins(:seat).where(phase_id: id).order("seats.power", :province).map(&:content)
      result = RulesEngine.adjudicate(position, orders) # an adjustment phase nobody entered still runs: that applies civil disorder
      step = RulesEngine.next_phase(result.position) # the winner is read before the phase of the position
      # A backstop: with the lock held this changes exactly one row. If it ever does not, the lock failed, so it is loud.
      changed = Phase.where(id: id, revealed_at: nil).update_all(adjudication: result, revealed_at: Time.current, updated_at: Time.current)
      raise Conflict unless changed == 1

      game.phases.create!(number: number + 1, position: step.position) unless step.winner
      :revealed
    end
    reload
    if status == :revealed
      game.broadcast_seat_status # the new phase has no submissions; an over game has no new phase and sends nothing
      game.broadcast_results_refresh # and every phone reloads
    end
    Reveal.new(status: status)
  end

  # What names an ending in the signed name of an over game's pages: the second this phase was revealed, as the history page writes it,
  # or nil while the phase is open (docs/behavior/live-updates.md, "The reveal refresh"). A reopening clears it and the next reveal writes a new one.
  #
  # @return [String, nil] the reveal time in whole seconds since 1970, or nil for an open phase
  def reveal_stamp = revealed_at&.to_i&.to_s

  # "Spring 1901 · Movement". Capitals are drawn by the stylesheet.
  #
  # @return [String] for example "Spring 1901 · Movement"
  def title = "#{position.season.to_s.capitalize} #{position.year} · #{position.phase.to_s.capitalize}"

  # Each game's latest phase in one query: the open phase, or, for a game that is over, the last one revealed. A reveal always
  # opens the phase after it, so the latest phase is the one with the highest number.
  #
  # @param ids [Array<Integer>] game ids
  # @return [Hash{Integer => Phase}] by game id; a game with no phase has no entry
  def self.latest_by_game(ids)
    where(game_id: ids).where("phases.number = (SELECT MAX(latest.number) FROM phases latest WHERE latest.game_id = phases.game_id)").index_by(&:game_id)
  end

  # Who has submitted in this phase, as a set of seat ids: the one reader of the submissions table outside Seat.
  def submitted_seat_ids = submissions.pluck(:seat_id).to_set

  # The seven powers in the gem's order, each with whether its seat has submitted, whether it has nothing to order and whether nobody
  # holds it. It reads seats, submissions, the position and whether this is the first phase: the one input of the status
  # partial, and so of every message the status stream carries. The state of a row is one rule: nothing to do, else submitted, else,
  # when unheld, not joined in the first phase and absent after it, else not submitted.
  #
  # @return [Array<Status>] one for each of the seven powers, in the gem's order
  def seat_statuses
    seats = game.seats.index_by(&:power)
    done = submitted_seat_ids
    duties = Duties.for_all(position)
    RulesEngine.powers.map do |power|
      id = power.id.to_s
      seat = seats[id]
      submitted = !seat.nil? && done.include?(seat.id)
      idle = duties.fetch(id).idle?
      Status.new(power: id, submitted: submitted, idle: idle, absent: !idle && !submitted && !seat&.held?, first_turn: first?)
    end
  end

  # Every power that has something to order and has not submitted, each with whether anyone holds its seat and whether the host stepped
  # into it: a power with nothing to order is never waited for. An unheld seat is
  # not held, so its power reads as one nobody holds. The step-in times come from the seat, which already answers for them.
  def pending
    seats = game.seats.index_by(&:power)
    done = submitted_seat_ids
    duties = Duties.for_all(position)
    RulesEngine.powers.filter_map do |power|
      id = power.id.to_s
      seat = seats[id]
      next if duties.fetch(id).idle?
      next if seat && done.include?(seat.id)

      Pending.new(power: id, seated: !!seat&.held?, stepped_in: !!seat && seat.step_in_times(self).any?)
    end
  end
end
