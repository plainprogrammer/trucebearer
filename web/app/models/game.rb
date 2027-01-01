# One game: its host account, its seats, its phases, and everything that changes them (docs/behavior/).
#
# Every writer of a phase takes the phase lock first, so a reveal, a save, a reissue, a position edit, a reopening and a draw end
# one after another. The class methods start a game and find one by its code; the instance methods read the phase, the history and
# the standings, and write through the named transactions.
class Game < ApplicationRecord
  # The shape of a public id, as Game.start! generates it with SecureRandom.alphanumeric(12). The channels parse stream names with it.
  PUBLIC_ID_PATTERN = /[A-Za-z0-9]{12}/

  # The account that hosts the game. A playtest game has none until it is claimed, and keeps its host token digest
  # until then. A game whose host deleted their account has neither, so nobody can claim it. The
  # games_have_no_link_beside_a_host check says a game never has both.
  belongs_to :host_account, class_name: "Account", optional: true, inverse_of: :hosted_games

  has_many :seats, dependent: :destroy
  # Declared after seats. No destroy path for a game exists today, and a game with a revealed phase could not be
  # destroyed anyway: a saved order of a revealed phase refuses to be destroyed.
  has_many :phases, -> { order(:number) }, dependent: :destroy

  # Raised when the power a phone asked for is already held.
  class SeatTaken < StandardError; end
  # Raised when joining is closed.
  class NotOpen < StandardError; end
  class NotHost < StandardError; end # the account a host write was made for no longer hosts the game
  class Over < StandardError; end # the game has no open phase
  class Retired < Over; end # the host retired the game: nothing plays on it again (docs/behavior/phase-lifecycle.md, "Retiring a game")

  class AlreadyFlagged < StandardError # the seat has a flag that has not ended; `flag` is that flag, or nil if it ended since
    attr_reader :flag

    def initialize(flag)
      @flag = flag
      super("a flag is already open")
    end
  end

  # A reopening that is refused. reason is :not_revealed, :chain or :not_latest.
  class NotReopenable < StandardError
    attr_reader :reason

    def initialize(reason)
      @reason = reason
      super(reason.to_s)
    end
  end

  # A draw that is refused. reason is :over, :chain, :none_revealed or :not_latest.
  class DrawRefused < StandardError
    attr_reader :reason

    def initialize(reason)
      @reason = reason
      super(reason.to_s)
    end
  end

  # A game just started: the game and the host's seat token, shown once.
  Started = Data.define(:game, :seat_token)

  # How many times a new game tries a join code before it gives up.
  CODE_TRIES = 5

  NAME_LIMIT = CleanName::LIMIT # characters, counted after cleaning; the games_name_is_none_or_1_to_40 check says the same

  # A game's name is cleaned in CleanName, which an account's name shares: the rules are in docs/behavior/games-and-joining.md, "The game name".
  def self.clean_name(value) = CleanName.call(value)

  # Active Record turns an array assigned to a string attribute into text before this runs, so the controller cleans the raw
  # parameter first.
  normalizes :name, with: ->(value) { clean_name(value) }
  validates :name, length: { maximum: NAME_LIMIT }

  scope :retired, -> { where.not(retired_at: nil) }
  scope :listed, -> { where(retired_at: nil) } # the games the home page lists

  # Whether the host has retired the game, read from the database and not from any object: what a writer asks inside its transaction.
  #
  # @param id [Integer] a game's id
  # @return [Boolean]
  def self.retired_now?(id) = uncached { retired.where(id: id).exists? }

  # True while this account is the game's host, read from the database and not from a loaded record or the query cache.
  #
  # @param id [Integer] a game's id
  # @param account_id [Integer] an account's id
  # @return [Boolean]
  def self.hosted_now?(id, account_id) = uncached { where(id: id, host_account_id: account_id).exists? }

  # What every host write asks first inside its transaction: the page's own check ran before the lock, and the account may have
  # been deleted or the game reassigned since (docs/behavior/phase-lifecycle.md, "Who may write for a host"). With no account
  # given, as for a seat's own write, it asks nothing.
  #
  # @param id [Integer] a game's id
  # @param account_id [Integer, nil] the account the write is made for
  # @return [void]
  # @raise [NotHost] when that account does not host the game
  def self.require_host_now!(id, account_id)
    raise NotHost if account_id && !hosted_now?(id, account_id)
  end

  def retired? = !retired_at.nil?

  # True once the game ended by play, a solo victory or a draw: it has no unrevealed phase. A game retired before that is not finished.
  def finished? = !phases.exists?(revealed_at: nil)

  def claimable? = host_account_id.nil? && host_token_digest.present?

  # The one atomic write of a claim (docs/behavior/access.md, "Playtest games and claiming"): only if no account has claimed the game and the digest is still the one the token matched.
  # True when this call attached the game, false when the token is wrong or another claim won.
  def self.claim!(game, account, token)
    return false unless game.claimable? && game.host_token?(token)

    where(id: game.id, host_account_id: nil, host_token_digest: game.host_token_digest)
      .update_all(host_account_id: account.id, host_token_digest: nil) == 1
  end

  # Hands the game to the account that claimed this seat, in one write: that account hosts it from now on, the game is marked
  # as taken over, and a record names the seat, which is the host's own from now on
  # (docs/behavior/access.md, "Deleting an account"). The caller has checked, under its lock, that the seat may take it.
  #
  # @param seat [Seat] a claimed seat of this game
  # @return [void]
  # @raise [ArgumentError] for a seat of another game or one with no claim, which would leave the game with no host
  def hand_to!(seat)
    raise ArgumentError, "not a claimed seat of this game" unless seat.game_id == id && seat.account_id

    transaction do
      update!(host_account_id: seat.account_id, host_by_handover: true)
      Handover.create!(seat: seat)
    end
  end

  # Leaves every game the account hosts with no host, and closes joining where it is still open: nobody could close it later.
  #
  # @param account_id [Integer] the host who goes
  # @return [void]
  def self.release_hosted!(account_id)
    now = Time.current
    where(host_account_id: account_id)
      .update_all([ "joining_closed_at = COALESCE(joining_closed_at, ?), updated_at = ?, host_account_id = NULL", now, now ])
  end

  # The maintainer's write: attaches or reassigns a game, whether it has a host account or not. It is the one write that takes
  # a game from an account, so the previous host is marked as having hosted and keeps the right to create games, unless the
  # game was only taken over. Being assigned a game gives the right, so the mark of a hand-over goes.
  #
  # @param game [Game] the game
  # @param account [Account] its new host
  # @return [Boolean]
  def self.assign_host!(game, account)
    transaction do
      previous, taken_over = where(id: game.id).pick(:host_account_id, :host_by_handover)
      Account.where(id: previous).update_all(hosted_a_game: true) if previous && previous != account.id && !taken_over
      game.update_columns(host_account_id: account.id, host_token_digest: nil, host_by_handover: false)
    end
  end

  # Makes a game hosted by the account, and the host's own seat, in one step. There is no host token. A clash on the
  # join code (or the public id) is retried (docs/behavior/games-and-joining.md, "The join code").
  #
  # @param power [String] the host's power id
  # @param host [Account] the signed-in account that hosts the game
  # @param name [String, nil] the cleaned game name, or nil
  # @return [Started] the game and the host's seat token (shown once)
  # @raise [ActiveRecord::RecordNotUnique] when a join code or public id still clashes after {CODE_TRIES} tries
  def self.start!(power:, host:, name: nil)
    tries = 0
    begin
      transaction(requires_new: true) do
        seat_token = Token.generate
        game = create!(public_id: SecureRandom.alphanumeric(12), host_account: host, join_code: JoinCode.generate, name: name)
        game.seats.create!(power: power, token_digest: Token.digest(seat_token), held_since: Time.current)
        game.phases.create!(number: 1, position: RulesEngine.starting_position)
        Started.new(game: game, seat_token: seat_token)
      end
    rescue ActiveRecord::RecordNotUnique
      tries += 1
      retry if tries < CODE_TRIES
      raise
    end
  end

  # The one open game that holds this code, or nil. Unknown, closed and malformed codes are all nil (docs/behavior/games-and-joining.md, "Joining a game").
  #
  # @param input [String, nil] what a person typed or scanned
  # @return [Game, nil] the one open game with that code, or nil for an unknown, closed or malformed code
  def self.open_by_code(input)
    code = JoinCode.normalize(input)
    code && where(joining_closed_at: nil).find_by(join_code: code)
  end

  def open? = joining_closed_at.nil?

  # The phase open for play, or nil once the game is over. Every screen that plays uses this one, so none of them can touch a revealed
  # phase or a retired game. A new game has one from the moment it is created.
  #
  # @return [Phase, nil] the phase being played, or nil once the game is over or retired
  def open_phase = phases.joins(:game).find_by(revealed_at: nil, games: { retired_at: nil })

  # A game with no phase open for play is over: the game was retired, or it ended by play (finished?). Read from the database.
  def over? = !phases.joins(:game).exists?(revealed_at: nil, games: { retired_at: nil })

  # The phase a page draws its header from: the open phase, else the latest, which a retired game may still hold unrevealed. A page never meets nil.
  #
  # @return [Phase] the open phase, or the latest phase when the game is over
  def current_phase = open_phase || phases.last

  Victory = Data.define(:power, :centers) # the winner's power id and the centers it holds after the fall

  # Who won and with how many centers, or nil. It asks the gem's next-phase step about the last revealed phase's stored
  # result, which is a pure function and so the same on every request. The centers are counted in the step's position, because the
  # change of ownership at the end of a fall happens inside the step and the stored result still shows the old owners.
  def victory
    return nil unless over?

    result = phases.last&.adjudication
    step = result && RulesEngine.next_phase(result.position)
    return nil unless step&.winner

    Victory.new(power: step.winner.to_s, centers: step.position.ownership.count { |_, owner| owner == step.winner })
  end

  # The board the map draws: its position, the open phase or else the latest (never nil, as current_phase), and whether it is final,
  # which is to say no phase is open for play.
  MapBoard = Data.define(:position, :phase, :final)

  # The board as the map shows it: the open phase's, or else the one the game ended on. A game ended by play shows the board its
  # standings count, without dislodged units; a game retired before it ended shows the board of the phase that was never revealed.
  #
  # @return [MapBoard]
  def map_board
    phase = current_phase
    return MapBoard.new(position: phase.position, phase: phase, final: false) if phase.revealed_at.nil? && !retired?

    ended = final_position
    MapBoard.new(position: ended ? RulesEngine.without_dislodged(ended) : phase.position, phase: phase, final: true)
  end

  Standing = Data.define(:power, :centers, :units) # one power's row of the final standings: its id and what it holds

  # The final standings of a game that has ended, or nil: one row for each of the seven powers, most centers first and then in the gem's
  # order. A draw's are read from the position the removed phase held, which keeps a host's correction of the board, except that a retreat phase's is
  # first given the change of ownership its fall ends with, which the gem makes only in the step after it; otherwise from the position the gem's
  # next-phase step gives for the last revealed phase, as `victory` reads it, so a center captured in the last fall is counted. Both are read as hash forms, whose `units` leave out a retreat position's dislodged units: they are held apart and are not counted.
  def standings
    return nil unless over?

    position = final_position
    return nil unless position

    hash = position.to_h
    rows = RulesEngine.powers.map { |power| power.id.to_s }.map do |id|
      Standing.new(power: id, centers: hash["ownership"].count { |_, owner| owner.to_s == id }, units: hash["units"].count { |unit| unit["power"] == id })
    end
    rows.each_with_index.sort_by { |row, index| [ -row.centers, index ] }.map(&:first)
  end

  # True on the pages of a spring phase opened after a fall whose adjustment phase the gem skipped. It is read from the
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
  # Phase#seat_statuses and nothing else, on a stream of its own that only the seat and host pages subscribe to (docs/behavior/live-updates.md, "Live status"). The message is built by seat_status_message, which SeatStatusChannel also sends to a subscriber as it arrives, so a broadcast and a catch-up cannot differ. With broadcast_results_refresh and broadcast_host_flags_refresh below, it is one of the only three places
  # the app broadcasts to a stream; spec/models/status_broadcast_scan_spec.rb enforces that. The render is outside the rescue so a broken
  # template raises everywhere; the cable call is inside it so a stored save is never answered with an error.
  def broadcast_seat_status
    message = seat_status_message
    return unless message # an over game has no open phase and no list to update

    begin
      Turbo::StreamsChannel.broadcast_stream_to(:seat_status, public_id, content: message)
    rescue StandardError => error
      Rails.logger.warn("seat status broadcast failed: #{error.class}")
    end
  end

  # The one status message: a single morph of the seven rows into the page's live list, or nil when the game is over.
  def seat_status_message
    open = open_phase
    return nil unless open # an over game has no list of who has submitted

    html = ApplicationController.render(partial: "shared/seat_status", locals: { statuses: open.seat_statuses })
    Turbo::StreamsChannel.turbo_stream_action_tag(:update, target: "seat-status", template: html, method: :morph)
  end

  # Tells every open seat page, host page, board map, order screen and picker, and every page of a finished game that says how it ended, that a phase was
  # revealed or reopened, the game drawn or the game retired, so each reloads itself through its own
  # authorized request. The message is a refresh with no content and no request id: it carries nothing about any order,
  # and the pages' access checks decide what each phone then sees. Only Phase#reveal!, Game#reopen_latest!, Game#declare_draw!, Game#retire! and Game#announce_host_change call it, and
  # spec/models/status_broadcast_scan_spec.rb enforces that. A failed cable call never fails a write that has already been stored.
  def broadcast_results_refresh
    Turbo::StreamsChannel.broadcast_stream_to(:results, public_id, content: refresh_message)
  rescue StandardError => error
    Rails.logger.warn("results broadcast failed: #{error.class}")
  end

  # The one refresh message: what a reveal and a change to the open board flags broadcast, and what ResultsChannel and HostFlagsChannel send a page that missed one.
  def refresh_message
    Turbo::StreamsChannel.turbo_stream_refresh_tag(request_id: nil)
  end

  # Tells every open host page of the game that its set of open board flags changed, so each reloads itself through its own authorized
  # request. The same message as the reveal's, with nothing about the flag in it. Only flag_board!, dismiss_board_flag! and edit_position! call it,
  # after their commit, and only when a flag was written or ended (spec/models/status_broadcast_scan_spec.rb enforces that). A failed cable call never
  # fails a write that has been stored.
  def broadcast_host_flags_refresh
    Turbo::StreamsChannel.broadcast_stream_to(:host_flags, public_id, content: refresh_message)
  rescue StandardError => error
    Rails.logger.warn("board flag broadcast failed: #{error.class}")
  end

  # Whether `account_id` is this game's host account, for the host-flag channel. False for no account, and for a game with no host account
  # (a playtest game not yet claimed has no host, and nil never equals nil here).
  def hosted_by?(account_id) = account_id.present? && host_account_id == account_id

  # The one format of a marker, for the name the host page draws and for the current one: "0" when there is no id, else the ids ascending
  # joined by a hyphen.
  def self.flag_marker(ids) = ids.empty? ? "0" : ids.sort.join("-")

  # What a host page shows now, as the name of the stream carries it: the ids of the open phase's open flags in ascending order joined by a hyphen,
  # "0" when there is none, and nil when no phase is open (an over game), which no page's marker equals.
  def open_flag_marker
    open = open_phase
    return nil unless open

    Game.flag_marker(BoardFlag.where(phase_id: open.id, cleared_at: nil).ids)
  end

  # The host's own seat, which needs no step-in: the seat of the game's latest hand-over, else the lowest id, which Game.start!
  # makes in the game's own transaction. No path deletes a seat, and releasing or reissuing one does not move this.
  #
  # @return [Seat]
  def host_seat
    ActiveRecord::Associations::Preloader.new(records: seats.to_a, associations: :handovers).call # nothing when loaded already
    latest = seats.flat_map { |seat| seat.handovers.to_a }.max_by { |row| [ row.created_at, row.id ] }
    latest ? seats.find { |seat| seat.id == latest.seat_id } : seats.min_by(&:id)
  end

  # Whether this seat's page says its holder hosts the game now (docs/behavior/access.md, "Deleting an account"): the latest
  # hand-over was to this seat, its account still hosts, the game goes on, and no phase has been revealed since.
  #
  # @param seat [Seat] a seat of this game
  # @return [Boolean]
  def new_host_notice?(seat)
    return false unless host_by_handover? && seat.account_id && seat.account_id == host_account_id # no query for any other game

    latest = Handover.of_game(id).order(:created_at, :id).last
    latest&.seat_id == seat.id && !over? && !revealed_since?(latest.created_at)
  end

  # One hand-over as a row of the history: when, and the power that took over. It belongs to no phase, so it is not one of
  # HISTORY_SOURCES, and it holds no account and no name.
  HandoverEntry = Data.define(:created_at, :power) do
    # @return [Symbol] :handover, which picks the row's template
    def kind = :handover
  end

  # Every hand-over of this game, oldest first.
  #
  # @return [Array<HandoverEntry>]
  def handover_entries = Handover.of_game(id).includes(:seat).order(:created_at, :id).map { |row| HandoverEntry.new(created_at: row.created_at, power: row.seat.power) }

  # Every step-in of this game, oldest first, for the history page. Read through the phases, never through an
  # association that reaches saved orders.
  def step_in_history = StepIn.joins(:phase).where(phases: { game_id: id }).includes(:phase, :seat).order(:id)

  # Every reissue of this game, oldest first. Read through the phases, as the step-ins are.
  def reissue_history = Reissue.joins(:phase).where(phases: { game_id: id }).includes(:phase, :seat).order(:id)

  # Every hand edit of the position in this game, oldest first. Read through the phases, as the other histories are.
  def position_edit_history = PositionEdit.joins(:phase).where(phases: { game_id: id }).includes(:phase).order(:id)

  # Every reopening of this game, oldest first. Read through the phases, as the other histories are.
  def reopening_history = Reopening.joins(:phase).where(phases: { game_id: id }).includes(:phase).order(:id)

  # Every draw of this game, oldest first. Read through the phases, as the other histories are.
  def draw_history = Draw.joins(:phase).where(phases: { game_id: id }).includes(:phase).order(:id)

  # One flag as a history entry: the shape #50 reads, and no note. The note column is never selected, so no entry can carry it.
  #
  # @!attribute [r] flag
  #   @return [BoardFlag] the flag the entry wraps
  # @!attribute [r] as_of
  #   @return [Time, nil] when given, the entry tells the flag as it stood then: an ending that came later does not show
  BoardFlagEntry = Data.define(:flag, :as_of) do
    delegate :id, :phase, :created_at, :kind, to: :flag

    def initialize(flag:, as_of: nil) = super

    # @return [Time, nil] when the flag ended, if this entry tells that
    def cleared_at = (flag.cleared_at if ending_shows?)
    # @return [String, nil] what ended the flag, if this entry tells that
    def cleared_by = (flag.cleared_by if ending_shows?)
    # @return [String] the id of the power that raised the flag
    def power = flag.seat.power
    # @return [nil] a flag's note is never part of a history entry
    def note = nil
    def host_only? = false
    def left_open? = as_of ? !ending_shows? : cleared_at.nil? && !phase.open?

    private

    def ending_shows? = as_of.nil? || (!flag.cleared_at.nil? && flag.cleared_at < as_of)
  end

  # Every board flag of this game, oldest first. Read through the phases, as the other histories are. It is a
  # source of the history page (HISTORY_SOURCES, docs/behavior/results-and-history.md, "Game history") and so of host_history, and not of seat_history, which is the step-ins' and the position edits' reader.
  def board_flag_history
    BoardFlag.joins(:phase).where(phases: { game_id: id })
             .select("board_flags.id, board_flags.phase_id, board_flags.seat_id, board_flags.created_at, board_flags.cleared_at, board_flags.cleared_by")
             .includes(:phase, :seat).order(:created_at, :id).map { |row| BoardFlagEntry.new(row) }
  end

  # The draws, each told how many reopenings its phase has now, from one grouped count.
  def draw_entries
    counts = Reopening.joins(:phase).where(phases: { game_id: id }).group(:phase_id).count
    draw_history.to_a.each { |row| row.reopenings_now = counts.fetch(row.phase_id, 0) }
  end

  # The latest draw of this game that stands, or nil: a draw is withdrawn by a reopening of its phase, and only the latest can stand.
  def draw
    entry = draw_entries.last
    entry unless entry.nil? || entry.withdrawn?
  end

  # The readers of the history's events (docs/behavior/results-and-history.md, "Game history", the merge point): each is a method of Game that answers a list of entries. An entry answers
  # `kind` (a symbol with a place in SEAT_HISTORY_ORDER), `created_at`, `phase`, `id` and `host_only?`. A new kind of event is three additions: a reader here,
  # a place in the kind order and a template in app/views/histories/entries (board drift, #49, was the first to use it).
  HISTORY_SOURCES = %i[reissue_history step_in_history board_flag_history position_edit_history reveal_entries reopening_entries draw_entries].freeze

  # The kind order at one instant. A reveal comes last of the seat events, because it closes the phase they belong to, and a
  # reopening comes after the reveal it undoes. A draw shares the reopening's place and is told apart by its rank. A board
  # flag comes before the position edit that ends it, so at one instant the flag reads first.
  SEAT_HISTORY_ORDER = { reissue: 0, step_in: 1, board_flag: 2, position_edit: 3, reveal: 4, reopening: 5, draw: 5 }.freeze

  # One reveal as a row of the history: it answers what the other rows answer, so the partial names no constant. It holds
  # the phase and nothing else, and only a revealed phase is ever wrapped.
  RevealEntry = Data.define(:phase) do
    # @return [Symbol] always :reveal
    def kind = :reveal
    # @return [Time] when the phase was revealed
    def created_at = phase.revealed_at
    # @return [Integer] the phase's id
    def id = phase.id
    def host_only? = false
  end

  # The reissues, the step-ins and the position edits together, oldest first. No page reads it now (the history page reads history_entries); it stays
  # because three test files still read it. At the same instant a reissue comes before a step-in
  # and a position edit after both.
  def seat_history
    (reissue_history.to_a + step_in_history.to_a + position_edit_history.to_a)
      .sort_by { |entry| [ entry.created_at, SEAT_HISTORY_ORDER.fetch(entry.kind), entry.id ] }
  end

  # The revealed phases as history rows, oldest first.
  #
  # @return [Array<RevealEntry>]
  def reveal_entries = history.map { |revealed| RevealEntry.new(phase: revealed) }

  # The reopenings, each carrying its number among its phase's reopenings (1 for the first): the rank that orders it against a draw and
  # the number the replaced-results link uses. One query.
  def reopening_entries
    rows = reopening_history.to_a
    rows.group_by(&:phase_id).each_value { |same| same.each_with_index { |row, index| row.ordinal = index + 1 } }
    rows
  end

  # The game's one history: every source's entries, oldest first. At one instant the rows of an earlier phase
  # come first, then within a phase a reissue, a step-in, a position edit, the reveal, then a draw or a reopening in the order they happened (rank), then
  # the id (compared within one kind).
  def history_entries
    HISTORY_SOURCES.flat_map { |source| send(source).to_a }
                   .sort_by { |entry| [ entry.created_at, entry.phase.number, SEAT_HISTORY_ORDER.fetch(entry.kind), entry.try(:rank).to_i, entry.id ] }
  end
  alias_method :host_history, :history_entries # kept as an alias; it also lists the draws

  # The retirement as the history page's first row. It belongs to no phase, so it is not one of HISTORY_SOURCES.
  RetirementEntry = Data.define(:created_at) do
    # @return [Symbol] :retirement, which picks the row's template
    def kind = :retirement
  end

  # The row that says when the host retired the game, or nil while it is not retired.
  #
  # @return [RetirementEntry, nil] the row
  def retirement_entry = (RetirementEntry.new(created_at: retired_at) if retired?)

  # When the latest edit that cleared orders was made in this phase, or nil: what a seat's notice says.
  def board_cleared_at(phase)
    kind = phase.position.phase
    PositionEdit.where(phase_id: phase.id).select { |edit| edit.clears_orders?(kind) }.map(&:created_at).max
  end

  # Closes joining for good; closing a closed game changes nothing. One conditional write, so a close that was in flight when the game was
  # retired can't move the time.
  #
  # @param by [Integer, nil] the host's account id for a host's request, which must still host the game
  # @return [void]
  # @raise [NotHost] when `by` no longer hosts the game
  def close_joining!(by: nil)
    transaction do
      Game.require_host_now!(id, by)
      Game.listed.where(id: id, joining_closed_at: nil).update_all(joining_closed_at: Time.current, updated_at: Time.current)
    end
    reload
  end

  # The host retires the game (docs/behavior/phase-lifecycle.md, "Retiring a game"): one conditional write under the lock every writer of a
  # phase takes, which also closes joining if it was open, then the refresh. Nothing else is written and nothing is removed.
  #
  # @param by [Integer, nil] the host's account id for a host's request, which must still host the game
  # @return [Boolean] true when this call retired the game, false when it already was
  # @raise [NotHost] when `by` no longer hosts the game
  def retire!(by: nil)
    written = transaction do
      phases.lock.find_by(revealed_at: nil)
      Game.require_host_now!(id, by)
      write_retirement!
    end
    reload
    broadcast_results_refresh if written # every phone reloads; a retired game has no status list, so no status message
    written
  end

  # What a retirement writes, for a caller already inside its own transaction: the host's (retire!) and an account deletion.
  #
  # @return [Boolean] true when this call retired the game
  def write_retirement!
    now = Time.current
    Game.listed.where(id: id).update_all([ "retired_at = ?, joining_closed_at = COALESCE(joining_closed_at, ?), updated_at = ?", now, now, now ]) == 1
  end

  # Reloads every phone of the game after an account deletion changed who hosts it, once the deletion has committed
  # (docs/behavior/live-updates.md, "The reveal refresh").
  #
  # @return [void]
  def announce_host_change
    broadcast_results_refresh
  end

  # A reveal a reopening took back counts too: the table saw it.
  def revealed_since?(time)
    phases.where("phases.revealed_at > ?", time).exists? ||
      Reopening.joins(:phase).where(phases: { game_id: id }).where("reopenings.revealed_at > ?", time).exists?
  end

  def host_token?(token) = Token.match?(token, host_token_digest)

  # Compares against every seat (seven at most) and never looks one up by digest (docs/behavior/access.md, "Seat tokens and cookies"). An unheld seat has no token, so it is
  # skipped and no value can match it.
  #
  # @param token [String, nil] a presented seat token
  # @return [Seat, nil] the held seat the token matches, compared on digests
  def seat_for(token)
    seats.to_a.find { |seat| seat.held? && Token.match?(token, seat.token_digest) }
  end

  # Takes a power for a new phone. Returns [seat, token]. Joining is checked inside the transaction (docs/behavior/games-and-joining.md, "Joining a game").
  #
  # @param power [String] the power id a phone asked for
  # @return [Array(Seat, String)] the new seat and its token
  # @raise [NotOpen] when joining is closed
  # @raise [SeatTaken] when the power is already held
  def take_seat!(power)
    token = Token.generate
    seat = transaction do
      raise NotOpen unless Game.where(id: id, joining_closed_at: nil).exists?

      seats.create!(power: power, token_digest: Token.digest(token), held_since: Time.current)
    end
    broadcast_seat_status # a held power is one more state to show; it rescues a cable failure, so a join never fails on it
    [ seat, token ]
  rescue ActiveRecord::RecordNotUnique
    raise SeatTaken
  end

  # Replaces the seat's digest. An unheld seat is reissued like any other: it gets a token and its held_since, once,
  # and is held from then on. The old token stops working with this write. The seat's saved orders and its submission for the open
  # phase go with it, so the host can't read them by opening the new seat link. The phase lock comes first, as in a
  # save, so a save from the old phone can't slip in between; the seat is read again under it, so two reissues of one unheld seat
  # never write held_since twice. Returns the new token.
  #
  # @param seat [Seat] the seat to hand to a new phone
  # @param by [Integer, nil] the host's account id for a host's request, which must still host the game
  # @return [String] the new token, shown once
  # @raise [Over] when the game has no open phase
  # @raise [NotHost] when `by` no longer hosts the game
  def reissue_seat!(seat, by: nil)
    token = Token.generate
    became_held = false
    withdrew = transaction do
      Game.require_host_now!(id, by)
      phase = lock_open_phase! # read under the lock, so a reveal can't slip in between; an over game has no phase to reissue in
      seat.reload
      became_held = !seat.held?
      seat.account_id_will_change! # a claim ends with the token: the NULL is written with the new digest, never left to change tracking
      seat.update!(token_digest: Token.digest(token), held_since: seat.held_since || Time.current, account_id: nil)
      withdrawn = seat.clear_orders!(phase)
      Reissue.record!(phase: phase, seat: seat) # the reissue and its record stand or fall together
      withdrawn # the block's value, as before: whether a submission was removed
    end
    broadcast_seat_status if withdrew || became_held # the seat had submitted and no longer has, or a power nobody held now has a holder
    token
  end

  StepInEntry = Data.define(:status, :row) # status :recorded, :taken (a joiner or a reissue got the seat first), :unheld_form (no marker for a power nobody holds) :revealed (the phase was revealed meanwhile) or :gone (a reopening removed it)

  # The host's confirmed step-in. The seat is looked up inside the transaction, so a join cannot slip in between. The marker
  # says the host read the unheld words: a held seat with it is not stepped into, and an unheld seat or no seat without it is not either.
  # The first step-in into a power with no seat makes the unheld seat, with no token and no held_since, in the same transaction as the record.
  # The phase is read again under the lock first, as in a save, so a reveal cannot slip in between the page's check and the write: a phase
  # revealed meanwhile is :revealed and nothing is written.
  def step_in!(phase, power, unheld:, by: nil)
    tries = 0
    begin
      transaction(requires_new: true) do
        Game.require_host_now!(id, by)
        refuse_if_retired!
        # Revealed meanwhile, or removed by a reopening: nothing is written either way.
        next StepInEntry.new(Phase.exists?(phase.id) ? :revealed : :gone, nil) unless phases.lock.find_by(id: phase.id, revealed_at: nil)

        # A locked read, so it skips the query cache: the page's checks made this same query earlier in the request, and a plain one
        # would be answered from before the lock, when a seat handed to a player meanwhile was still unheld.
        seat = seats.lock.find_by(power: power)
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

  # The powers with nothing to order, which the status list reads from the position alone.
  def idle_powers(position) = Duties.for_all(position).select { |_power, duties| duties.idle? }.keys
  private :idle_powers

  # One hand edit of the open phase's position by the host. It runs under the phase lock, builds the new
  # position through RulesEngine, refuses a change that changes nothing, stores the position, clears every seat's orders when the edit
  # clears them (units moved; in an adjustment phase an owner edit too, docs/behavior/orders.md, "What a seat has to do"), and writes the record, all in one transaction.
  # Returns the new PositionEdit row. The status stream hears of it after the commit when a submitted state was withdrawn, as for a
  # reissue, after every edit of a retreat or adjustment phase, whose duties are read from the position, and after a movement-phase
  # edit that takes a power's last unit or gives one its first.
  def edit_position!(number, intent, by: nil)
    withdrew = false
    duties_move = false
    ended_flag = false
    row = transaction do
      Game.require_host_now!(id, by)
      phase = lock_open_phase! # read under the lock, so a reveal can't slip in between
      raise(number > phase.number ? Phase::Gone : Phase::Revealed) unless phase.number == number # a later number is a phase a reopening removed

      result = PositionEdit.apply(phase.position, intent)
      raise RulesEngine::EditRefused.new(:no_change) if result.position == phase.position

      kind = phase.position.phase
      idle_before = idle_powers(phase.position)
      phase.update!(position: result.position)
      entry = PositionEdit.create!(phase: phase, detail: result.detail)
      ended_flag = BoardFlag.end_open!(phase, powers: entry.powers, by: "edit", at: entry.created_at).any? # the ending stands or falls with the edit
      withdrew = seats.map { |seat| seat.clear_orders!(phase) }.any? if entry.clears_orders?(kind)
      duties_move = kind != :movement || idle_before != idle_powers(result.position)
      entry
    end
    broadcast_seat_status if withdrew || duties_move
    broadcast_host_flags_refresh if ended_flag # a banner on an open host page is gone
    row
  end
  # The seat's flag that the board in the app does not match the table. Under the phase lock, as a save, a reissue and
  # a position edit run: the open phase is read there and its number compared with the one the form named, so a stale form can never flag
  # a later phase. Returns the new row. Raises Phase::Gone (a reopening took the phase back), Phase::Revealed, Over, or AlreadyFlagged.
  def flag_board!(seat, number, note)
    phase_id = nil
    row = transaction do
      phase = lock_open_phase!
      raise(number > phase.number ? Phase::Gone : Phase::Revealed) unless phase.number == number

      phase_id = phase.id
      open = BoardFlag.where(phase_id: phase.id, seat_id: seat.id, cleared_at: nil).order(:id).last
      raise AlreadyFlagged.new(open) if open

      BoardFlag.create!(phase: phase, seat: seat, note: note)
    end
    broadcast_host_flags_refresh # a new flag is a banner on every open host page
    row
  rescue ActiveRecord::RecordNotUnique # the index is the backstop for a second writer; the row is looked up in the phase the transaction locked
    raise AlreadyFlagged.new(BoardFlag.where(phase_id: phase_id, seat_id: seat.id, cleared_at: nil).order(:id).last)
  end

  # The host dismisses an open flag. Under the phase lock, with the number compared as flag_board! does. It ends the flag
  # only if that row, by id, belongs to the locked open phase and has not ended; otherwise it writes nothing and returns nil. Returns the
  # ended flag.
  def dismiss_board_flag!(number, id, by: nil)
    flag = transaction do
      Game.require_host_now!(self.id, by)
      phase = lock_open_phase!
      raise(number > phase.number ? Phase::Gone : Phase::Revealed) unless phase.number == number

      found = BoardFlag.where(phase_id: phase.id, cleared_at: nil).find_by(id: id)
      found&.end!("dismissed", Time.current)
      found
    end
    broadcast_host_flags_refresh if flag # only a flag that ended changes what a host page shows
    flag
  end

  Preview = Data.define(:orders, :step_ins, :reissued, :board_changes, :title) # the reopening's warning; built from the next phase

  # The latest revealed phase when it can be reopened now: not while the open phase is itself reopened. The host page's entry.
  def reopenable_phase = (history.last unless retired? || open_phase&.reopened?)

  # What the confirmation says will be discarded, or nil when no phase follows (a game that is over). A total over all seats, never an order.
  def reopen_preview
    open = open_phase
    return nil unless open

    Preview.new(orders: open.order_total, step_ins: StepIn.where(phase_id: open.id).count, reissued: Reissue.where(phase_id: open.id).count,
                board_changes: PositionEdit.where(phase_id: open.id).count, title: open.title)
  end

  # The host takes back the reveal of phase `number`, the latest revealed phase. One transaction, under the lock every
  # writer of a phase takes: the phase after it goes with what it holds (the append-only records are snapshotted into the record first),
  # `number` loses its results and its revealed time, and the record is written. The broadcasts follow the commit, as a reveal's do. Returns
  # the reopened phase. Raises NotReopenable (:not_revealed, :chain, :not_latest) for a phase that can't be reopened now.
  def reopen_latest!(number, by: nil)
    target = transaction do
      open = phases.lock.find_by(revealed_at: nil)
      Game.require_host_now!(id, by)
      refuse_if_retired!
      # Everything below is read uncached, as declare_draw! reads: the controller asked the same questions earlier in this request, and the query cache
      # would answer them again from before the lock, so a reveal that committed after the controller's checks and before this lock could still pass
      # the "latest revealed phase" check. A locked query skips the cache, a plain one does not.
      self.class.uncached do
        target = phases.find_by(number: number)
        raise NotReopenable.new(:not_revealed) unless target&.revealed_at
        raise NotReopenable.new(:chain) if open&.reopened?
        raise NotReopenable.new(:not_latest) unless target.id == history.last.id

        snapshot = open ? discard_phase!(open) : { "phase" => nil, "step_ins" => [], "seat_reissues" => [], "board_changes" => [], "drift_flags" => [] }
        target.reopenings.create!(results: target.adjudication, position: target.position, revealed_at: target.revealed_at, discarded: snapshot)
        # Both columns in one statement (the all-or-nothing check), after the removed phase is gone (the one-open-phase index).
        Phase.where(id: target.id).update_all(adjudication: nil, revealed_at: nil, updated_at: Time.current)
        target
      end
    end
    broadcast_seat_status # the reopened phase keeps who had submitted, so the list changes
    broadcast_results_refresh # and every phone reloads
    target.reload
  end

  # The first reason a draw after phase `number` can't be declared now, in the order docs/behavior/phase-lifecycle.md, "Ending a game" gives, or nil. declare_draw! reads it again under the lock.
  def draw_refusal(number)
    open = open_phase
    return :over unless open
    return :chain if open.reopened?

    latest = history.last
    return :none_revealed unless latest

    :not_latest unless latest.number == number
  end

  # The latest revealed phase when a draw can be declared after it now: not in a game that is over, and not while the open phase is a reopened one.
  def declarable_phase = (history.last if draw_refusal(history.last&.number.to_i).nil?)

  # The host ends the game by a draw after phase `number`, the latest revealed phase. One transaction, under the lock every writer
  # of a phase takes: the open phase goes with what it holds (its append-only records snapshotted into the draw first, as a reopening's are) and one
  # draws row names the phase the draw follows. The game then has no open phase, so it is over. The broadcast follows the commit. Returns the Draw.
  # Raises DrawRefused (:over, :chain, :none_revealed, :not_latest) for a draw that can't be declared now.
  def declare_draw!(number, by: nil)
    row = transaction do
      phases.lock.find_by(revealed_at: nil) # the lock every writer of a phase takes
      Game.require_host_now!(id, by)
      refuse_if_retired!
      # Everything below is read uncached: the controller asked the same questions in this request, and the query cache would answer them again from before
      # the lock, which is the stale read that two taps (or a reveal) could exploit. A locked query skips the cache, a plain one does not.
      self.class.uncached do
        reason = draw_refusal(number)
        raise DrawRefused.new(reason) if reason

        open = open_phase
        target = history.last
        position = open.position
        snapshot = discard_phase!(open)
        Draw.create!(phase: target, reopenings_before: target.reopenings.count, discarded: snapshot, position: position)
      end
    end
    broadcast_results_refresh # every phone reloads; an over game has no status list to update, so no status message
    row
  end

  private

  # What every writer asks first inside its transaction, under the lock: a request that passed its page's checks before a retirement writes nothing.
  def refuse_if_retired! = (raise Retired if Game.retired_now?(id))

  # The unrevealed phase of a game still in play, locked. Raises Retired, else Over.
  def lock_open_phase!
    refuse_if_retired!
    phases.lock.find_by(revealed_at: nil) || raise(Over)
  end

  # The position a draw's standings are counted in. A draw declared in a retreat phase leaves the phase's orders unplayed, so the position is
  # the phase as it stands, and the gem's change of ownership is made on it as it would be after the retreats: a dislodged unit captures nothing, and a
  # retreat that was never played is not counted. A spring retreat position comes back unchanged. Every other phase is read as stored, an adjustment
  # phase having been given its ownership when it opened.
  def position_of_draw(draw)
    position = draw.position
    position.phase == :retreat ? RulesEngine.capture_centers(position) : position
  end

  # The position a game ended by play is counted and shown from, or nil for a game that did not end that way: a draw's, else the
  # one the next-phase step gives for the last revealed phase.
  def final_position
    ended_by = draw
    return position_of_draw(ended_by) if ended_by

    result = phases.last&.adjudication
    result && RulesEngine.next_phase(result.position).position
  end

  # Removes the open phase with everything in it and returns the snapshot of its append-only records. The rows of those
  # records are removed with a class-level delete on purpose: they are moved into the reopening, not lost.
  def discard_phase!(open)
    stamp = ->(row) { row.created_at.utc.iso8601(6) }
    rows = ->(model) { model.where(phase_id: open.id).order(:id) }
    snapshot = {
      "phase" => { "number" => open.number, "title" => open.title },
      "step_ins" => rows.(StepIn).includes(:seat).map { |row| { "power" => row.seat.power, "at" => stamp.(row) } },
      "seat_reissues" => rows.(Reissue).includes(:seat).map { |row| { "power" => row.seat.power, "at" => stamp.(row) } },
      "board_changes" => rows.(PositionEdit).map { |row| { "detail" => row.detail, "at" => stamp.(row) } },
      # The power, when it was raised, and how and when it ended; never the player's note
      "drift_flags" => rows.(BoardFlag).includes(:seat).map { |row| { "power" => row.seat.power, "at" => stamp.(row), "ended_at" => row.cleared_at&.utc&.iso8601(6), "ended_by" => row.cleared_by } }
    }
    open.discard_orders! # the phase's own `dependent: :destroy` removes who had submitted, while it is still open
    [ StepIn, Reissue, PositionEdit, BoardFlag ].each { |model| model.where(phase_id: open.id).delete_all }
    open.destroy!
    snapshot
  end
end
