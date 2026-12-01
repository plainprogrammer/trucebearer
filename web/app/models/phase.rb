# One turn of a game (spec 022 D1). It is created with its starting position and stays open until the host reveals it.
# Season, year and phase type are read from the position, so they live in one place.
class Phase < ApplicationRecord
  belongs_to :game
  has_many :submissions, dependent: :destroy # who has submitted is the one per-seat fact the host may read
  has_many :reopenings, -> { order(:id) } # the host's reopenings of this phase, oldest first (spec 047 D5)

  attribute :position, RulesObjectType.position
  attribute :adjudication, RulesObjectType.adjudication

  # A revealed phase's position is what it was adjudicated from, so it can be replayed and never changes (spec 027 D7). reveal! writes
  # with update_all, which skips this.
  validate { errors.add(:position, "can't change after the reveal") if revealed_at_in_database && position_changed? }

  # One power the reveal screen waits for (spec 048 D5): seated is whether a phone holds its seat, and stepped_in whether the host has
  # stepped into it in this phase (a time is recorded, never an order).
  Pending = Data.define(:power, :seated, :stepped_in) do
    def initialize(power:, seated:, stepped_in: false) = super
  end
  # One power's row in the status list (spec 024 FR-1). idle is the third state, "Nothing to do" (spec 046 D7): it is read from the
  # position alone and is false unless a retreat or adjustment phase leaves the power nothing to order. absent is the fourth (spec 048 D3):
  # nobody holds the power and it has not submitted; it is false whenever the power is idle or has submitted.
  Status = Data.define(:power, :submitted, :idle, :absent) do
    def initialize(power:, submitted:, idle: false, absent: false) = super
  end

  class Revealed < StandardError; end # the phase is no longer open
  class Gone < Revealed; end # a reopening removed the phase (spec 047 D10): every `rescue Phase::Revealed` covers it too
  class Conflict < StandardError; end # the reveal's conditional write changed no row (spec 022 D8, a backstop)

  # True while no reveal has been committed, read from the database and not from this object (spec 022 AC-6.5).
  def self.open?(id) = uncached { where(id: id, revealed_at: nil).exists? }

  def open? = revealed_at.nil?

  # True while the phase is open again after a reopening, and until it is revealed once more (spec 047 D3, D6).
  def reopened? = open? && reopenings.exists?

  # The reopening with this number among the phase's reopenings, 1 for the first, or nil (spec 050 D9). The one way a controller reaches the record.
  def replaced_by(index) = index.positive? ? reopenings.to_a[index - 1] : nil

  # With reveal!, the only places that name the saved-orders model (spec 047 D13): the total for the reopening's warning, and the removal
  # of them with the phase. The names and the comments here avoid the table's name, because the boundary scan counts every match.
  def order_total = SavedOrder.where(phase_id: id).count

  def discard_orders! = SavedOrder.where(phase_id: id).destroy_all # each destroy runs the open-phase guard, which holds: this phase is open

  Reveal = Data.define(:status) # :revealed, or :already when an earlier request did it

  # The reveal (spec 022 FR-7, D8). The transaction's first statement is the lock; whoever gets it second finds the phase
  # revealed and changes nothing. In one step, for a phase of any type: adjudicate the stored orders of every seat through
  # RulesEngine, ask the gem's next-phase step what follows, store the outcomes with the revealed time, and open the phase the
  # step names, unless it names a winner, in which case no phase is opened and the game is over (spec 046 D3, D11). Any error
  # rolls all of it back. Callers rescue RulesEngine::InvalidInput.
  def reveal!
    status = transaction do
      begin
        lock!
      rescue ActiveRecord::RecordNotFound
        raise Gone # a reopening removed this phase between the request's check and this lock (spec 047 D10)
      end
      next :already unless open?

      orders = SavedOrder.joins(:seat).where(phase_id: id).order("seats.power", :province).map(&:content)
      result = RulesEngine.adjudicate(position, orders) # an adjustment phase nobody entered still runs: that applies civil disorder
      step = RulesEngine.next_phase(result.position) # the winner is read before the phase of the position (spec 046 D3)
      # A backstop: with the lock held this changes exactly one row. If it ever does not, the lock failed, so it is loud.
      changed = Phase.where(id: id, revealed_at: nil).update_all(adjudication: result, revealed_at: Time.current, updated_at: Time.current)
      raise Conflict unless changed == 1

      game.phases.create!(number: number + 1, position: step.position) unless step.winner
      :revealed
    end
    reload
    if status == :revealed
      game.broadcast_seat_status # the new phase has no submissions (spec 024 D3); an over game has no new phase and sends nothing
      game.broadcast_results_refresh # and every phone reloads (spec 025 D3)
    end
    Reveal.new(status: status)
  end

  # "Spring 1901 · Movement". Capitals are drawn by the stylesheet.
  def title = "#{position.season.to_s.capitalize} #{position.year} · #{position.phase.to_s.capitalize}"

  # Who has submitted in this phase, as a set of seat ids: the one reader of the submissions table outside Seat (spec 048 D2).
  def submitted_seat_ids = submissions.pluck(:seat_id).to_set

  # The seven powers in the gem's order, each with whether its seat has submitted, whether it has nothing to order and whether nobody
  # holds it. It reads seats, submissions and the position only (spec 024 D2, spec 046 D7, spec 048 D3): the one input of the status
  # partial, and so of every message the status stream carries. The state of a row is one rule: nothing to do, else submitted, else
  # absent when unheld, else not submitted.
  def seat_statuses
    seats = game.seats.index_by(&:power)
    done = submitted_seat_ids
    duties = Duties.for_all(position)
    RulesEngine.powers.map do |power|
      id = power.id.to_s
      seat = seats[id]
      submitted = !seat.nil? && done.include?(seat.id)
      idle = duties.fetch(id).idle?
      Status.new(power: id, submitted: submitted, idle: idle, absent: !idle && !submitted && !seat&.held?)
    end
  end

  # Every power that has something to order and has not submitted, each with whether anyone holds its seat and whether the host stepped
  # into it (spec AC-4.1, AC-4.13, spec 046 AC-5.1, spec 048 D5): a power with nothing to order is never waited for. An unheld seat is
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
