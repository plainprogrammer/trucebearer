class Game < ApplicationRecord
  # The shape of a public id, as Game.start! generates it with SecureRandom.alphanumeric(12). The channels parse stream names with it (spec 024 D10).
  PUBLIC_ID_PATTERN = /[A-Za-z0-9]{12}/

  has_many :seats, dependent: :destroy
  # Declared after seats. No destroy path for a game exists today, and a game with a revealed phase could not be
  # destroyed anyway: a saved order of a revealed phase refuses to be destroyed (spec 022 AC-6.5).
  has_many :phases, -> { order(:number) }, dependent: :destroy

  class SeatTaken < StandardError; end
  class NotOpen < StandardError; end
  class Over < StandardError; end # the game has no open phase (spec 046 D11)

  Started = Data.define(:game, :host_token, :seat_token)

  CODE_TRIES = 5

  NAME_LIMIT = 40 # characters, counted after cleaning (spec 121 D2); the games_name_is_none_or_1_to_40 check says the same
  NAME_CONTROLS = /[\p{Cc}\p{Cf}&&[^[:space:]\u200C\u200D]]/ # control and format characters, except whitespace and the two joiners
  NAME_SPACES = /[[:space:]\u115F\u1160\u3164\uFFA0\u2800]+/ # whitespace and the blank-looking fillers
  NAME_VISIBLE = /[\p{L}\p{N}\p{P}\p{S}]/

  # The one place a game's name is cleaned (spec 121 D2): control and format characters (which include the bidirectional ones and
  # the invisible spaces) go, every run of whitespace becomes one space, and a result with nothing visible in it, or a value that is
  # not text, is no name (nil).
  def self.clean_name(value)
    return nil unless value.is_a?(String)

    cleaned = value.gsub(NAME_CONTROLS, "").gsub(NAME_SPACES, " ").strip
    cleaned.match?(NAME_VISIBLE) ? cleaned : nil
  end

  # Active Record turns an array assigned to a string attribute into text before this runs, so the controller cleans the raw
  # parameter first (spec 121 FR-1).
  normalizes :name, with: ->(value) { clean_name(value) }
  validates :name, length: { maximum: NAME_LIMIT }

  # Makes a game and the host's seat in one step. A clash on the join code (or the public id) is retried (spec FR-3).
  def self.start!(power:, name: nil)
    tries = 0
    begin
      transaction(requires_new: true) do
        host_token = Token.generate
        seat_token = Token.generate
        game = create!(public_id: SecureRandom.alphanumeric(12), host_token_digest: Token.digest(host_token),
                       join_code: JoinCode.generate, name: name)
        game.seats.create!(power: power, token_digest: Token.digest(seat_token), held_since: Time.current)
        game.phases.create!(number: 1, position: RulesEngine.starting_position)
        Started.new(game: game, host_token: host_token, seat_token: seat_token)
      end
    rescue ActiveRecord::RecordNotUnique
      tries += 1
      retry if tries < CODE_TRIES
      raise
    end
  end

  # The one open game that holds this code, or nil. Unknown, closed and malformed codes are all nil (spec D4).
  def self.open_by_code(input)
    code = JoinCode.normalize(input)
    code && where(joining_closed_at: nil).find_by(join_code: code)
  end

  def open? = joining_closed_at.nil?

  # The phase players are playing, or nil once the game is over (spec 046 D11). Every writer (the reveal, a save, a reissue, a position
  # edit, a step-in) uses this one, so none of them can touch a revealed phase. A new game has one from the moment it is created
  # (spec 022 FR-1).
  def open_phase = phases.find_by(revealed_at: nil)

  # A game with no open phase is over: every reveal opens the next phase in its own transaction except the one that ends the game
  # (spec 046 D11), so "over" needs no column.
  def over? = !phases.exists?(revealed_at: nil)

  # The phase a page draws its header from: the open phase, or the last revealed one when the game is over, so a page never meets nil.
  def current_phase = open_phase || phases.last

  Victory = Data.define(:power, :centers) # the winner's power id and the centers it holds after the fall

  # Who won and with how many centers, or nil (spec 046 D11). It asks the gem's next-phase step about the last revealed phase's stored
  # result, which is a pure function and so the same on every request. The centers are counted in the step's position, because the
  # change of ownership at the end of a fall happens inside the step and the stored result still shows the old owners.
  def victory
    return nil unless over?

    result = phases.last&.adjudication
    step = result && RulesEngine.next_phase(result.position)
    return nil unless step&.winner

    Victory.new(power: step.winner.to_s, centers: step.position.ownership.count { |_, owner| owner == step.winner })
  end

  # True on the pages of a spring phase opened after a fall whose adjustment phase the gem skipped (spec 046 D8). It is read from the
  # gem again, from the previous phase's stored result, and not stored; it compares no position, so a host's edit of the open phase
  # does not hide it.
  def adjustment_skipped?
    open = open_phase
    return false unless open&.position&.phase == :movement

    result = history.last&.adjudication
    !result.nil? && RulesEngine.next_phase(result.position).skipped == :adjustment
  end

  # The phases already revealed, oldest first.
  def history = phases.where.not(revealed_at: nil)

  # Tells every open seat page and host page which seats have submitted. One snapshot of the seven states, rendered from
  # Phase#seat_statuses and nothing else, on a stream of its own that only the seat and host pages subscribe to (spec 024
  # D1, D2, D4). The message is built by seat_status_message, which SeatStatusChannel also sends to a subscriber as it arrives
  # (D10), so a broadcast and a catch-up cannot differ. With broadcast_results_refresh below, it is one of the only two places the
  # app sends to the cable; spec/models/status_broadcast_scan_spec.rb enforces that. The render is outside the rescue so a broken
  # template raises everywhere; the cable call is inside it so a stored save is never answered with an error (D7).
  def broadcast_seat_status
    message = seat_status_message
    return unless message # an over game has no open phase and no list to update (spec 046 D11)

    begin
      Turbo::StreamsChannel.broadcast_stream_to(:seat_status, public_id, content: message)
    rescue StandardError => error
      Rails.logger.warn("seat status broadcast failed: #{error.class}")
    end
  end

  # The one status message: a single morph of the seven rows into the page's live list (spec 024 D2, D10), or nil when the game is over.
  def seat_status_message
    open = open_phase
    return nil unless open # an over game has no list of who has submitted (spec 046 D11)

    html = ApplicationController.render(partial: "shared/seat_status", locals: { statuses: open.seat_statuses })
    Turbo::StreamsChannel.turbo_stream_action_tag(:update, target: "seat-status", template: html, method: :morph)
  end

  # Tells every open seat page, host page, order screen and picker that a phase was revealed, so each reloads itself through its own
  # authorized request (spec 025 D1, D3). The message is a refresh with no content and no request id: it carries nothing about any order,
  # and the pages' access checks decide what each phone then sees. Only Phase#reveal! calls it, and spec/models/status_broadcast_scan_spec.rb
  # enforces that. A failed cable call never fails a reveal that has already been stored.
  def broadcast_results_refresh
    Turbo::StreamsChannel.broadcast_stream_to(:results, public_id, content: results_refresh_message)
  rescue StandardError => error
    Rails.logger.warn("results broadcast failed: #{error.class}")
  end

  # The one refresh message: what a reveal broadcasts, and what ResultsChannel sends a page that missed it (spec 024 D10).
  def results_refresh_message
    Turbo::StreamsChannel.turbo_stream_refresh_tag(request_id: nil)
  end

  # The host's own seat: the lowest id. Game.start! makes it in the game's own transaction and no path deletes a seat (spec 026 D5).
  def host_seat = seats.min_by(&:id)

  # Every step-in of this game, oldest first, for the host page (spec 026 D6). Read through the phases, never through an
  # association that reaches saved orders.
  def step_in_history = StepIn.joins(:phase).where(phases: { game_id: id }).includes(:phase, :seat).order(:id)

  # Every reissue of this game, oldest first (spec 026 D10). Read through the phases, as the step-ins are.
  def reissue_history = Reissue.joins(:phase).where(phases: { game_id: id }).includes(:phase, :seat).order(:id)

  # Every hand edit of the position in this game, oldest first (spec 027 D4). Read through the phases, as the other histories are.
  def position_edit_history = PositionEdit.joins(:phase).where(phases: { game_id: id }).includes(:phase).order(:id)

  # Spec 026 D11: the kind order at one instant. A reveal comes last, because it closes the phase the other rows belong to.
  SEAT_HISTORY_ORDER = { reissue: 0, step_in: 1, position_edit: 2, reveal: 3 }.freeze

  # One reveal as a row of the host page's history: it answers what the other rows answer, so the partial names no constant. It holds
  # the phase and nothing else, and only a revealed phase is ever wrapped.
  RevealEntry = Data.define(:phase) do
    def kind = :reveal
    def created_at = phase.revealed_at
    def id = phase.id
  end

  # The reissues, the step-ins and the position edits together, oldest first; at the same instant a reissue comes before a step-in
  # (spec 026 D10) and a position edit after both (spec 027 D4).
  def seat_history
    (reissue_history.to_a + step_in_history.to_a + position_edit_history.to_a)
      .sort_by { |entry| [ entry.created_at, SEAT_HISTORY_ORDER.fetch(entry.kind), entry.id ] }
  end

  # The host page's one history (spec 026 D11): the seat history and the reveals, oldest first. At one instant the rows of an earlier
  # phase come first, then within a phase a reissue, a step-in, a position edit and the reveal, then the id (compared within one kind).
  def host_history
    (seat_history + history.map { |revealed| RevealEntry.new(phase: revealed) })
      .sort_by { |entry| [ entry.created_at, entry.phase.number, SEAT_HISTORY_ORDER.fetch(entry.kind), entry.id ] }
  end

  # When the latest edit that moved units was made in this phase, or nil: what a seat's notice says (spec 027 D3).
  def board_cleared_at(phase)
    kind = phase.position.phase
    PositionEdit.where(phase_id: phase.id).select { |edit| edit.clears_orders?(kind) }.map(&:created_at).max
  end

  def close_joining!
    update!(joining_closed_at: Time.current) if open?
  end

  def host_token?(token) = Token.match?(token, host_token_digest)

  # Compares against every seat (seven at most) and never looks one up by digest (spec FR-2). An unheld seat has no token, so it is
  # skipped and no value can match it (spec 048 D7).
  def seat_for(token)
    seats.to_a.find { |seat| seat.held? && Token.match?(token, seat.token_digest) }
  end

  # Takes a power for a new phone. Returns [seat, token]. Joining is checked inside the transaction (spec FR-7).
  def take_seat!(power)
    token = Token.generate
    seat = transaction do
      raise NotOpen unless Game.where(id: id, joining_closed_at: nil).exists?

      seats.create!(power: power, token_digest: Token.digest(token), held_since: Time.current)
    end
    broadcast_seat_status # a held power is one more state to show (spec 048 D3, AC-1.5); it rescues a cable failure, so a join never fails on it
    [ seat, token ]
  rescue ActiveRecord::RecordNotUnique
    raise SeatTaken
  end

  # Replaces the seat's digest. An unheld seat (spec 048 D7) is reissued like any other: it gets a token and its held_since, once,
  # and is held from then on. The old token stops working with this write. The seat's saved orders and its submission for the open
  # phase go with it, so the host can't read them by opening the new seat link (spec 022 D9). The phase lock comes first, as in a
  # save, so a save from the old phone can't slip in between; the seat is read again under it, so two reissues of one unheld seat
  # never write held_since twice (spec 048 D2). Returns the new token.
  def reissue_seat!(seat)
    token = Token.generate
    became_held = false
    withdrew = transaction do
      phase = phases.lock.find_by(revealed_at: nil) || raise(Over) # read under the lock, so a reveal can't slip in between; an over game has no phase to reissue in (spec 046 D11)
      seat.reload
      became_held = !seat.held?
      seat.update!(token_digest: Token.digest(token), held_since: seat.held_since || Time.current)
      withdrawn = seat.clear_orders!(phase)
      Reissue.record!(phase: phase, seat: seat) # spec 026 D10: the reissue and its record stand or fall together
      withdrawn # the block's value, as before: whether a submission was removed (spec 024 D3)
    end
    broadcast_seat_status if withdrew || became_held # the seat had submitted and no longer has (spec 024 D3), or a power nobody held now has a holder (spec 048 D3)
    token
  end

  StepInEntry = Data.define(:status, :row) # status :recorded, :taken (a joiner won the seat), :unheld_form (no marker for a power nobody holds) or :revealed (the phase was revealed meanwhile)

  # The host's confirmed step-in (spec 048 D7). The seat is looked up inside the transaction, so a join cannot slip in between. The marker
  # says the host read the unheld words: a held seat with it is not stepped into, and an unheld seat or no seat without it is not either.
  # The first step-in into a power with no seat makes the unheld seat, with no token and no held_since, in the same transaction as the record.
  # The phase is read again under the lock first, as in a save, so a reveal cannot slip in between the page's check and the write: a phase
  # revealed meanwhile is :revealed and nothing is written.
  def step_in!(phase, power, unheld:)
    tries = 0
    begin
      transaction(requires_new: true) do
        next StepInEntry.new(:revealed, nil) unless phases.lock.find_by(id: phase.id, revealed_at: nil)

        seat = seats.find_by(power: power)
        next StepInEntry.new(:taken, nil) if seat&.held? && unheld
        next StepInEntry.new(:unheld_form, nil) if !seat&.held? && !unheld

        seat ||= seats.create!(power: power, token_digest: nil, held_since: nil)
        StepInEntry.new(:recorded, StepIn.record!(phase: phase, seat: seat))
      end
    rescue ActiveRecord::RecordNotUnique
      retry if (tries += 1) < 2 # another request made the seat between our lookup and our insert: look again
      raise
    end
  end

  # One hand edit of the open phase's position by the host (spec 027 D1, D3, D4, D7). It runs under the phase lock, builds the new
  # position through RulesEngine, refuses a change that changes nothing, stores the position, clears every seat's orders when the edit
  # clears them (units moved; in an adjustment phase an owner edit too, spec 046 D16), and writes the record, all in one transaction.
  # Returns the new PositionEdit row. The status stream hears of it after the commit when a submitted state was withdrawn, as for a
  # reissue (spec 024 D3), and after every edit of a retreat or adjustment phase, whose duties are read from the position (D16).
  def edit_position!(number, intent)
    withdrew = false
    duties_move = false
    row = transaction do
      phase = phases.lock.find_by(revealed_at: nil) || raise(Over) # read under the lock, so a reveal can't slip in between
      raise Phase::Revealed unless phase.number == number

      result = PositionEdit.apply(phase.position, intent)
      raise RulesEngine::EditRefused.new(:no_change) if result.position == phase.position

      kind = phase.position.phase
      phase.update!(position: result.position)
      entry = PositionEdit.create!(phase: phase, detail: result.detail)
      withdrew = seats.map { |seat| seat.clear_orders!(phase) }.any? if entry.clears_orders?(kind)
      duties_move = kind != :movement
      entry
    end
    broadcast_seat_status if withdrew || duties_move
    row
  end
end
