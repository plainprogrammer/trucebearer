# What the orders endpoint, the order screen and the picker share (spec 023 FR-1, FR-2).
module OrderScreen
  extend ActiveSupport::Concern

  private

  # A phase of this game that exists and is not later than the open one. Anything else is the stranger response, except a seat's own screen
  # for a number above the latest phase: that is a page drawn for a phase a reopening removed, and the seat goes to its seat page, where the
  # notice is (spec 047 D7, which amends spec 022 for a seat's own GET only).
  def find_phase_or_stranger
    @phase = find_phase(@game)
    return if @phase && @phase.number <= @game.current_phase.number

    if request.get? && !@stepped_in_page && beyond_latest?
      own_orders_headers # the redirect is about a seat's own orders too (spec 022 AC-7.6)
      return redirect_to(game_path(@game.public_id), status: :see_other)
    end

    stranger!(@game)
  end

  # A plain number above the game's latest phase.
  def beyond_latest? = params[:number].to_s.match?(/\A[1-9][0-9]*\z/) && params[:number].to_i > @game.current_phase.number

  # A GET for a revealed phase's own orders URL is sent to that phase's results (spec 025 D5), so a phone that was looking at its orders
  # when the host revealed lands on the results. A stepped-in URL keeps the 409 page (spec 026 AC-3.8), and a PUT keeps it too.
  def revealed_get
    return render_revealed if @stepped_in_page

    redirect_to game_seat_results_path(@game.public_id, @phase.number), status: :see_other
  end

  def render_revealed
    @step_in = nil # a refusal page has no bar (spec 026 D7); its link still follows the stepped-in URLs
    render("seat_orders/revealed", status: :conflict)
  end

  # A page about a seat's own orders is never cached and never leaks its address (spec 022 AC-7.6, spec 023 AC-3.7).
  def own_orders_headers
    no_store
    response.set_header("Referrer-Policy", "no-referrer")
  end
end
