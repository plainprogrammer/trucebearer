# The viewer of a reading page (spec 050 D1, D9): the signed-in host account (host?), even when the browser also holds a seat cookie, else a seat cookie, else a stranger.
# A page that includes it is never a stepped-in page: it loads no step-in, so its answer has no bar.
module ReadingAccess
  private

  def require_reader
    @game = find_game
    @host = !!(@game && host?(@game))
    @seat = @game && seat_of(@game)
    stranger!(@game) unless @host || @seat
  end
end
