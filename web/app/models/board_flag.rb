# A seat's flag that the board in the app does not match the table (spec 049). It holds board facts and the player's own note: no order, no
# count of orders, nothing about who has submitted. Written by Game#flag_board!, ended by Game#edit_position! (an edit that touches the
# power) or Game#dismiss_board_flag!; a reveal never ends it, it only stops the flag being open (D5).
class BoardFlag < ApplicationRecord
  NOTE_LIMIT = 140
  ENDINGS = %w[edit dismissed].freeze

  belongs_to :phase
  belongs_to :seat

  validates :note, length: { maximum: NOTE_LIMIT }
  validates :cleared_by, inclusion: { in: ENDINGS }, allow_nil: true
  validate :ending_is_whole
  validate :only_the_ending_changes, on: :update

  # An ended row is fixed. A row with no ending can be changed only by ending it (the validation above); the app never deletes one.
  def readonly? = (persisted? && cleared_at_in_database.present?) || super
  before_destroy { raise ActiveRecord::ReadOnlyRecord, "a flag is never deleted" }

  def kind = :board_flag
  def power = seat.power
  def open? = cleared_at.nil? && phase.open?

  # The note as stored: one line, single-spaced, or nil when there is nothing in it (spec 049 D2). A non-string is no note.
  def self.clean_note(raw) = raw.is_a?(String) ? raw.squish.presence : nil

  # The flag the seat last raised in the phase, whatever became of it, or nil: what the seat page shows.
  def self.latest_for(seat, phase) = where(seat_id: seat.id, phase_id: phase.id).order(:id).last

  # The flags still open in an open phase, in power order: the host page's banners.
  def self.open_in(phase) = where(phase_id: phase.id, cleared_at: nil).joins(:seat).includes(:seat).order("seats.power")

  # Ends one flag, once (spec 049 D5).
  def end!(by, at) = update!(cleared_at: at, cleared_by: by)

  # Ends every open flag of the phase whose seat holds one of `powers`, all at `at`. The caller holds the phase lock.
  def self.end_open!(phase, powers:, by:, at:) = open_in(phase).where(seats: { power: powers }).each { |flag| flag.end!(by, at) }

  private

  def ending_is_whole
    errors.add(:cleared_at, "and cleared_by go together") unless cleared_at.nil? == cleared_by.nil?
  end

  def only_the_ending_changes
    errors.add(:base, "a flag changes only by being ended") unless (changed - %w[cleared_at cleared_by]).empty?
  end
end
