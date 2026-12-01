class GamesController < ApplicationController
  rate_limit to: 10, within: 5.minutes, scope: :games_create, by: -> { client_key }, with: -> { too_many_tries }, only: :create
  before_action :require_passphrase_set, only: %i[new create]

  def new; end

  def create
    # The comparison always runs, so a missing guess takes the same path (spec AC-1.7).
    return form_error("That passphrase isn't right.") unless Passphrase.correct?(params[:passphrase])

    power = RulesEngine.powers.find { |candidate| candidate.id.to_s == params[:power].to_s }
    return form_error("Pick one of the seven powers.") unless power

    name = Game.clean_name(params[:name])
    return form_error("Keep the name to #{Game::NAME_LIMIT} characters or fewer.") if name && name.length > Game::NAME_LIMIT

    started = Game.start!(power: power.id.to_s, name: name)
    remember(:host, started.game, started.host_token)
    remember(:seat, started.game, started.seat_token)
    flash[:host_token] = started.host_token
    redirect_to game_host_path(started.game.public_id)
  end

  def show
    @game = find_game
    @seat = @game && seat_of(@game)
    return stranger!(@game) unless @seat

    return if send_to_step_in(@game, @seat)

    load_step_in(@game)
    @host = host?(@game)
    @over = @game.over? # an over game has no duties, no orders and no status to draw (spec 046 D11)
    @phase = @game.current_phase
    unless @over
      @duties = Duties.for(@phase.position, @seat.power)
      @units = @duties.total
      @ordered = @seat.ordered_count(@phase, among: @duties.order_provinces)
      @flag = BoardFlag.latest_for(@seat, @phase) # the seat's own flag, for the board check (spec 049 D6)
    end
    no_store # the page can carry the orders of a revealed phase (spec 025 D9); set after the access checks above
    latest = @game.history.last
    @results = latest && PhaseResults.new(latest)
    @earlier = @game.history.reorder(number: :desc).offset(1).to_a
  end

  private

  def require_passphrase_set
    return if Passphrase.configured?

    Rails.logger.warn("#{Passphrase::ENV_NAME} is not set: creating games is refused")
    render "games/turned_off", status: :forbidden
  end

  def form_error(message)
    @error = message
    @name = Game.clean_name(params[:name])&.first(Game::NAME_LIMIT) # the host's own text back, cut so a huge post is not echoed (spec 121 D2)
    render :new, status: :unprocessable_content
  end
end
