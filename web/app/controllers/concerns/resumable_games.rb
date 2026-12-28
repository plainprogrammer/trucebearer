# The games this browser can resume (docs/behavior/games-and-joining.md, "The home page"). A cookie is only a claim: a game is listed from a cookie
# only when the same signed-cookie and digest checks every game page uses accept it, and nothing is read about a game before that. The
# signed-in account's own games and the games it holds a claimed seat in are two more sources.
# (All of its methods are private, so this reference documents the module and its constants; the methods carry comments in the source.)
module ResumableGames
  extend ActiveSupport::Concern

  LIMIT = 40 # distinct ids examined, in the order the request sent them (docs/behavior/games-and-joining.md, "The home page")
  # The cookie names the home page reads as game cookies: `host_` or `seat_` followed by a public id.
  NAME = /\A(?:host|seat)_(.+)\z/
  # One card of the home page's list: the game, its latest phase, the power the browser holds (or nil), whether the account hosts
  # it, where the card links, and whether it is a "Claim your games" card.
  Entry = Data.define(:game, :phase, :power, :host, :href, :claim) do
    def initialize(claim: false, **rest) = super(claim: claim, **rest) # the style guide's samples build entries without it
  end
  SOURCES = %i[cookie_games account_games claimed_games].freeze # a later source is one more name here

  private

  # Every source answers rows of [game, host, seat]; a game that more than one source names is one card.
  def resumable_games
    rows = SOURCES.flat_map { |source| send(source) }.group_by { |game, *| game.id }.values.map do |group|
      [ group.first.first, group.any? { |_, host, _| host }, group.filter_map { |_, _, seat| seat }.first ]
    end
    entries_for(rows)
  end

  # The games a valid host_ cookie could claim, as cards that open the claim page.
  def claimable_games = entries_for(claim_proof_games.map { |game| [ game, false, nil ] }, claim: true)

  # The loaded games whose host_ cookie is still a valid claim proof: no query beyond the loading of the cookies' games.
  def claim_proof_games = (@claim_proof_games ||= cookie_loaded.select { |game| cookie_proof(game) })

  # The distinct games named by host_ and seat_ cookies, at most LIMIT in all, loaded once for both lists.
  def cookie_loaded
    @cookie_loaded ||= begin
      ids = request.cookies.keys.filter_map { |name| name[NAME, 1] }.select { |id| id.match?(GameAccess::PUBLIC_ID_SHAPE) }.uniq.first(LIMIT)
      ids.empty? ? [] : Game.includes(:seats).where(public_id: ids).to_a
    end
  end

  # A seat cookie is only a claim: a game is listed only when seat_of accepts it. A game whose host_ cookie still proves a
  # claim is listed under "Claim your games" instead. A retired game is on no list, from any source.
  def cookie_games
    cookie_loaded.filter_map do |game|
      next if game.retired? || cookie_proof(game)

      seat = seat_of(game)
      [ game, host?(game), seat ] if seat
    end
  end

  def account_games
    return [] unless Current.account

    Current.account.hosted_games.listed.includes(:seats).order(created_at: :desc, id: :desc).limit(LIMIT).map { |game| [ game, true, seat_of(game) ] }
  end

  # The games the signed-in account holds a claimed seat in, newest first, at most LIMIT, read as the claim is now, so a
  # released or reissued seat is not here. A game the claim list holds is left out, so it is on one list or the other. Two
  # queries: the games, with the account's claimed game ids as a subquery, and their seats, which host_seat and seat_of read.
  def claimed_games
    return [] unless Current.account

    account_id = Current.account.id
    Game.listed.where(id: Current.account.claimed_seats.select(:game_id)).where.not(id: claim_proof_games.map(&:id))
        .includes(:seats).order(created_at: :desc, id: :desc).limit(LIMIT)
        .map { |game| [ game, false, game.seats.find { |seat| seat.account_id == account_id } ] }
  end

  # Each game's latest phase in one query: the open phase, or, for a game that is over, the last one revealed. A reveal always opens the
  # phase after it, so the latest phase is the one with the highest number. For the rows [game, host, seat]; no rows, no query.
  def entries_for(rows, claim: false)
    return [] if rows.empty?

    phases = Phase.where(game_id: rows.map { |game, *| game.id })
                  .where("phases.number = (SELECT MAX(latest.number) FROM phases latest WHERE latest.game_id = phases.game_id)").index_by(&:game_id)
    rows.sort_by { |game, *| [ -game.created_at.to_f, -game.id ] }.filter_map do |game, host, seat|
      phase = phases[game.id]
      next unless phase # a game with no phase at all is dropped, never an error; an over game is listed with its last phase

      own = host ? (seat if seat == game.host_seat) : seat
      href = claim ? game_host_link_path(game.public_id) : (host ? own_seat_target(game) : game_path(game.public_id))
      Entry.new(game: game, phase: phase, power: own&.power, host: host, claim: claim, href: href)
    end
  end
end
