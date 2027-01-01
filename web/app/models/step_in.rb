# One time the host confirmed entering another seat for a phase. The row is the record, and it is also what the
# step-in cookie names. It never changes and is never deleted. It holds no order and no count of orders.
class StepIn < ApplicationRecord
  LIFETIME = 30.minutes

  belongs_to :phase
  belongs_to :seat

  validate { errors.add(:seat, "is not in this game") unless seat && phase && seat.game_id == phase.game_id }

  # A written row can't be changed or removed: update and destroy raise ActiveRecord::ReadOnlyRecord (a reopening or a draw moves the rows of a removed phase into its own record, docs/behavior/phase-lifecycle.md, "Reopening a revealed phase").
  def readonly? = persisted? || super

  # Written only for a phase that still exists: a reopening or a draw may have removed it since the page was drawn.
  def self.record!(phase:, seat:)
    transaction do
      raise Phase::Gone unless Phase.exists?(phase.id)

      create!(phase: phase, seat: seat)
    end
  end

  def kind = :step_in
  def host_only? = false

  # Active while the phase is still open (read from the database, so a reveal ends it at once) and for LIFETIME after entering. A
  # step-in made before the phase's latest reopening is over with it: the host confirms again (docs/behavior/phase-lifecycle.md, "Reopening a revealed phase").
  # One made at or before the game's latest hand-over is over too, the equal instant included: the new host confirms their own.
  def active?
    reopened_at = phase.reopenings.maximum(:created_at)
    handed_at = Handover.latest_at(phase.game_id)
    created_at > LIFETIME.ago && (reopened_at.nil? || created_at >= reopened_at) && (handed_at.nil? || created_at > handed_at) && Phase.open?(phase_id)
  end
end
