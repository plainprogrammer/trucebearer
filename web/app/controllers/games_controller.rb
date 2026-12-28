class GamesController < ApplicationController
  rate_limit to: 10, within: 5.minutes, scope: :games_create, by: -> { client_key }, with: -> { too_many_tries }, only: :create
  before_action(only: :new) { remember_return(new_game_path) } # before require_account, which redirects
  before_action :require_account, only: %i[new create] # after the rate limit, so a 429 comes first
  before_action :require_host_right, only: %i[new create]

  def new; end

  def create
    power = RulesEngine.powers.find { |candidate| candidate.id.to_s == params[:power].to_s }
    return form_error("Pick one of the seven powers.") unless power

    name = Game.clean_name(params[:name])
    return form_error("Keep the name to #{Game::NAME_LIMIT} characters or fewer.") if name && name.length > Game::NAME_LIMIT

    started = Game.start!(power: power.id.to_s, name: name, host: Current.account)
    remember(:seat, started.game, started.seat_token)
    redirect_to game_host_path(started.game.public_id)
  end

  def show
    @game = find_game
    @seat = @game && seat_of(@game)
    return stranger!(@game) unless @seat

    return if send_to_step_in(@game, @seat)

    load_step_in(@game)
    @host = host?(@game)
    @phase = @game.current_phase
    # An over game has no duties, orders or status. A retired one is over with its phase still unrevealed. The other half is read from the
    # phase the page's stream is named for, not asked again.
    @over = @game.retired? || !@phase.open?
    unless @over
      @duties = Duties.for(@phase.position, @seat.power)
      @ordered = @seat.ordered_count(@phase, among: @duties.order_provinces)
      @flag = BoardFlag.latest_for(@seat, @phase) # the seat's own flag, for the board check
      @statuses = @phase.seat_statuses # read once: the list and the turn block are drawn from the same seven
      @turn_block = TurnBlock.for_seat(power: @seat.power, duties: @duties, ordered: @ordered, statuses: @statuses, host: @host)
    end
    no_store # the page can carry the orders of a revealed phase; set after the access checks above
    latest = @game.history.last
    @results = latest && PhaseResults.new(latest)
    @earlier = @game.history.reorder(number: :desc).offset(1).to_a
  end

  private

  # On an invite-only instance only an account with host right creates a game. Joining, playing and hosting a game that
  # exists ask nothing of it. With no admin nobody new can get the right, which the operator is told in the log.
  def require_host_right
    return if Current.account.may_create_games?

    unless Account.exists?(admin: true)
      Rails.logger.warn("This instance is invite-only and no account is an admin, so nobody new can be invited: run bin/rails admins:add EMAIL=<address>.")
    end
    render :by_invitation, status: :forbidden
  end

  def form_error(message)
    @error = message
    @name = Game.clean_name(params[:name])&.first(Game::NAME_LIMIT) # the host's own text back, cut so a huge post is not echoed
    render :new, status: :unprocessable_content
  end
end
