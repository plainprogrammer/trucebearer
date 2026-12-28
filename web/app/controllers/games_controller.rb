class GamesController < ApplicationController
  rate_limit to: 10, within: 5.minutes, scope: :games_create, by: -> { client_key }, with: -> { too_many_tries }, only: :create
  before_action(only: :new) { remember_return(new_game_path) } # before require_account, which redirects
  before_action :require_account, only: %i[new create] # after the rate limit, so a 429 comes first

  def new; end

  def create
    # When the instance has a passphrase the comparison always runs, so a missing guess takes the same path.
    # Without one, creating needs only the account.
    return form_error("That passphrase isn't right.") if Passphrase.configured? && !Passphrase.correct?(params[:passphrase])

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
      @units = @duties.total
      @ordered = @seat.ordered_count(@phase, among: @duties.order_provinces)
      @flag = BoardFlag.latest_for(@seat, @phase) # the seat's own flag, for the board check
    end
    no_store # the page can carry the orders of a revealed phase; set after the access checks above
    latest = @game.history.last
    @results = latest && PhaseResults.new(latest)
    @earlier = @game.history.reorder(number: :desc).offset(1).to_a
  end

  private

  def form_error(message)
    @error = message
    @name = Game.clean_name(params[:name])&.first(Game::NAME_LIMIT) # the host's own text back, cut so a huge post is not echoed
    render :new, status: :unprocessable_content
  end
end
