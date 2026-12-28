# A seat's "This doesn't match the table" flag. Seat only: the cookie's own seat, never a stepped-in one.
class BoardFlagsController < ApplicationController
  before_action :require_seat
  before_action :no_store

  TOO_LONG = "Keep the note to #{BoardFlag::NOTE_LIMIT} characters.".freeze
  RETIRED = "This game was retired. Nothing was sent to the host.".freeze

  def create
    phase = find_phase(@game)
    return stranger!(@game) unless phase && phase.number <= @game.current_phase.number

    return back("info", RETIRED) if @game.retired? # before the note is looked at, so a long one gets the same answer

    note = BoardFlag.clean_note(note_param)
    return back("danger", TOO_LONG) if note && note.length > BoardFlag::NOTE_LIMIT

    @game.flag_board!(@seat, phase.number, note)
    back
  rescue Phase::Gone
    back("info", "That phase was taken back. Nothing was sent to the host.")
  rescue Game::Retired # before Game::Over, its superclass
    back("info", RETIRED)
  rescue Phase::Revealed, Game::Over
    back("info", "That phase was already revealed. Nothing was sent to the host.")
  rescue Game::AlreadyFlagged => error
    at = error.flag && " at #{helpers.strip_tags(helpers.table_time(error.flag.created_at))}"
    back("info", "You already told the host#{at}.")
  end

  private

  # A string field of the nested form; anything else is no note. The note is never put in the flash.
  def note_param
    fields = params[:flag]
    fields.respond_to?(:key?) ? fields[:note] : nil
  end

  def back(kind = nil, text = nil)
    flash[:banner] = { "kind" => kind, "text" => text } if kind
    redirect_to game_path(@game.public_id), status: :see_other
  end
end
