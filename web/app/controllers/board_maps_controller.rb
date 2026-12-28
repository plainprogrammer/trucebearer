# The board map: a page with the picture and the board in words, and the picture itself. Both are a seat's alone, by the seat
# page's own check, and both are made from one reading of the board, so the words, the address and the drawing cannot differ
# (docs/behavior/board.md, "The board map").
class BoardMapsController < ApplicationController
  # The image's ".svg" extension would have a refusal looked for as an SVG page, which there is none of.
  before_action(only: :image) { request.format = :html }
  before_action :require_seat
  before_action :read_board

  def show
    no_store # the next board is a new address, which only a page drawn now can name
  end

  def image
    unless request.path_parameters[:fingerprint] == @map.fingerprint
      no_store
      return redirect_to(game_board_image_path(@game.public_id, @map.fingerprint), status: :see_other)
    end

    # An address names one drawing for good, so the phone may keep it. private: no shared cache holds a game's board.
    expires_in 365.days, immutable: true
    render body: @map.cached_svg, content_type: "image/svg+xml"
  end

  private

  def read_board
    @board = @game.map_board
    @map = BoardMap.new(@board.position)
  end
end
