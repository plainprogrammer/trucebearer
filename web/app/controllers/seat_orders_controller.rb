# A seat's own orders for one phase: the order screen and the endpoint behind every pick. The
# endpoint, its partial-update meaning and its refusals are unchanged.
class SeatOrdersController < ApplicationController
  include OrderScreen
  before_action :require_seat
  before_action :find_phase_or_stranger
  # A page or a redirect about a seat's own orders is never cached (docs/behavior/secrecy.md, "No-store pages"). It runs after require_seat, so a stranger
  # page carries no such header, which is right: it has nothing to cache.
  before_action :own_orders_headers

  def show
    return revealed_get unless @phase.open?
    return retired_get if @game.retired?

    load_page
  end

  def update
    return render_retired if @game.retired? # first: any phase, and a body that cannot be read
    return render_revealed unless @phase.open?

    entries = order_entries
    return refuse(Seat::UNREADABLE) unless entries

    host = Current.account.id if @stepped_in_page # a stepped-in save is the host's write
    result = @seat.save_orders!(@phase, entries, submit: params[:submit] == "1", by: host)
    submitted = params[:submit] == "1" && result.submitted
    # The seat page says what a Submit did. A stepped-in host has no such page for this seat, so stays here and is told.
    return redirect_to game_path(@game.public_id), status: :see_other if submitted && !@stepped_in_page

    flash[:banner] = { "kind" => "info", "text" => "Submitted." } if submitted
    redirect_to orders_path_for(@phase.number), status: :see_other
  rescue Seat::Refusal => error
    refuse(error.message)
  rescue Phase::Gone # a reopening removed the phase under this save
    @taken_back = true
    render_revealed
  rescue Phase::Revealed
    render_revealed
  rescue Game::Retired
    render_retired
  rescue Seat::Stale
    @game.seats.reset # the seat list cached for this request still has the old digest; the dead cookie must fail against the new one
    stranger!(@game)
  end

  private

  # nil when `orders` is present and is not a hash of text; {} when it is absent (a submit alone).
  def order_entries
    raw = params[:orders]
    return {} if raw.nil?
    return nil unless raw.respond_to?(:to_unsafe_h)

    hash = raw.to_unsafe_h
    hash.values.all?(String) ? hash : nil
  end

  def load_page
    @duties = Duties.for(@phase.position, @seat.power)
    @units = @duties.orderable_units.sort_by { |unit| unit.location.province.to_s }
    @stored = @seat.orders_for(@phase)
    @convoyed = OwnConvoys.provinces(@phase.position, @stored) # this seat's own orders and no other's (secrecy)
    @ordered = @seat.ordered_count(@phase, among: @duties.order_provinces)
    @submitted = @seat.submitted?(@phase)
  end

  def refuse(sentence)
    @refusal = sentence
    load_page
    render :show, status: :unprocessable_content
  end
end
