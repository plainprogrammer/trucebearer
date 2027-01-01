class ReissuesController < ApplicationController
  before_action :require_host
  before_action :no_store, only: :show # it can say the seat is claimed
  before_action :find_seat
  before_action :game_over!, if: -> { @game.over? }, only: %i[show create] # an over game has no phase to reissue a seat in

  def show; end

  def create
    flash[:seat_token] = @game.reissue_seat!(@seat, by: Current.account.id)
    redirect_to game_seat_qr_path(@game.public_id, @seat.power)
  rescue Game::Over # a reveal that ended the game landed after the check above
    game_over!
  end

  # The new code, shown once (docs/behavior/access.md, "Seat links and reissue"). A reload finds no token and goes back to the host page.
  def qr
    @token = flash[:seat_token]
    return no_store if @token
    return game_over! if @game.retired? # there is nothing left to reissue

    redirect_to game_host_path(@game.public_id), notice: "That QR code is shown once. Reissue the seat to make a new one."
  end

  private

  def find_seat
    @seat = @game.seats.find_by(power: params[:power])
    stranger!(@game) unless @seat
  end
end
