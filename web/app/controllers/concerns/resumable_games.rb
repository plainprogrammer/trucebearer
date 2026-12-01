# The games this browser can resume (spec 028 D2, D3; spec 043 D6). A cookie is only a claim: a game is listed from a cookie only when
# the same signed-cookie and digest checks every game page uses accept it, and nothing is read about a game before that. The signed-in
# account's own games are one more source.
module ResumableGames
  extend ActiveSupport::Concern

  LIMIT = 40 # distinct ids examined, in the order the request sent them (D2)
  NAME = /\A(?:host|seat)_(.+)\z/
  Entry = Data.define(:game, :phase, :power, :host, :href, :claim) do
    def initialize(claim: false, **rest) = super(claim: claim, **rest) # the style guide's samples build entries without it
  end
  SOURCES = %i[cookie_games account_games].freeze # a later source (#44's claimed seats) is one more name here

  private

  # Every source answers rows of [game, host, seat]; a game that more than one source names is one card.
  def resumable_games
    rows = SOURCES.flat_map { |source| send(source) }.group_by { |game, *| game.id }.values.map do |group|
      [ group.first.first, group.any? { |_, host, _| host }, group.filter_map { |_, _, seat| seat }.first ]
    end
    entries_for(rows)
  end

  # The games a valid host_ cookie could claim (spec 043 D5), as cards that open the claim page.
  def claimable_games = entries_for(cookie_loaded.select { |game| cookie_proof(game) }.map { |game| [ game, false, nil ] }, claim: true)

  # The distinct games named by host_ and seat_ cookies, at most LIMIT in all (spec 028 D2), loaded once for both lists.
  def cookie_loaded
    @cookie_loaded ||= begin
      ids = request.cookies.keys.filter_map { |name| name[NAME, 1] }.select { |id| id.match?(GameAccess::PUBLIC_ID_SHAPE) }.uniq.first(LIMIT)
      ids.empty? ? [] : Game.includes(:seats).where(public_id: ids).to_a
    end
  end

  # A seat cookie is only a claim: a game is listed only when seat_of accepts it (spec 028 D2). A game whose host_ cookie still proves a
  # claim is listed under "Claim your games" instead (spec 043 AC-6.6).
  def cookie_games
    cookie_loaded.filter_map do |game|
      next if cookie_proof(game)

      seat = seat_of(game)
      [ game, host?(game), seat ] if seat
    end
  end

  def account_games
    return [] unless Current.account

    Current.account.hosted_games.includes(:seats).order(created_at: :desc, id: :desc).limit(LIMIT).map { |game| [ game, true, seat_of(game) ] }
  end

  # Each game's latest phase in one query: the open phase, or, for a game that is over, the last one revealed. A reveal always opens the
  # phase after it, so the latest phase is the one with the highest number (spec 046 D11). For the rows [game, host, seat]; no rows, no query.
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
