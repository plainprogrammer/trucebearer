# Every game, newest first, and of each only what its own host sees: no seat, order or code. There is nothing to do to a game here.
module Admin
  class GamesController < BaseController
    def index
      @games = Game.includes(:host_account).order(created_at: :desc, id: :desc).to_a
      @phases = Phase.latest_by_game(@games.map(&:id))
    end
  end
end
