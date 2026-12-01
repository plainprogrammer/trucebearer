# What every seat and the host may read of the game so far (spec 050 D1). Never a stepped-in page: it has no :power in its path, and it loads no step-in.
# It writes nothing and sets no cookie, and its answer to a viewer is no-store, set after the access check so the stranger response stays the one everyone gets.
class HistoriesController < ApplicationController
  include ReadingAccess

  before_action :require_reader
  before_action :no_store

  def show
    @history = GameHistory.new(@game, host: @host)
  end
end
