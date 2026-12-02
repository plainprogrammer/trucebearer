class HomeController < ApplicationController
  include ResumableGames

  def index
    no_store # the page varies with the cookies
    @games = resumable_games
    @claimable = claimable_games
  end
end
