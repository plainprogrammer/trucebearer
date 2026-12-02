# One time the host confirmed entering another seat for a phase (spec 026 D1). The row is the record, and it is also what the
# step-in cookie names (D2). It never changes and is never deleted. It holds no order and no count of orders.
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

  # Active while the phase is still open (read from the database, so a reveal ends it at once) and for LIFETIME after entering (D2). A
  # step-in made before the phase's latest reopening is over with it: the host confirms again (docs/behavior/phase-lifecycle.md, "Reopening a revealed phase").
  def active?
    reopened_at = phase.reopenings.maximum(:created_at)
    created_at > LIFETIME.ago && (reopened_at.nil? || created_at >= reopened_at) && Phase.open?(phase_id)
  end
end
