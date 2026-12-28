class HomeController < ApplicationController
  include ResumableGames

  def index
    no_store # the page varies with the cookies
    @games = resumable_games
    @claimable = claimable_games
    @may_create = !signed_in? || Current.account.may_create_games? # a signed-out person is sent to sign in first
  end
end
