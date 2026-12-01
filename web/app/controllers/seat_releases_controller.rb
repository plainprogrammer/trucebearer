# A signed-in account lets go of a seat it claimed (spec 044 D9). It removes the claim and nothing else: the cookie, the orders and the
# submission stay. Every seat is found through the account's own, so a game it holds no seat in is the same 404 as one that does not exist.
class SeatReleasesController < ApplicationController
  before_action :no_store
  before_action :require_account
  before_action :find_seat

  def show; end

  def destroy
    Seat.where(id: @seat.id, account_id: Current.account.id).update_all(account_id: nil, updated_at: Time.current)
    flash[:banner] = { "kind" => "info", "text" => "Released #{helpers.power_name(@seat.power)}." }
    redirect_to account_path, status: :see_other
  end

  private

  def find_seat
    @seat = Current.account.claimed_seats.joins(:game).find_by!(games: { public_id: params[:public_id] })
  end
end
