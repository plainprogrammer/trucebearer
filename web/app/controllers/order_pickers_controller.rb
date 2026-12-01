# One picker step for one of the seat's units (spec 023 D1, D2, FR-2). A GET never writes: the last pick is a form that PUTs to the
# orders endpoint. The headers run before the unit check, so the stranger page of a wrong province carries them too; it shows every
# seat the same thing, so nothing leaks.
class OrderPickersController < ApplicationController
  include OrderScreen
  before_action :require_seat
  before_action :find_phase_or_stranger
  before_action :own_orders_headers

  def show
    return revealed_get unless @phase.open?

    @province = params[:province].to_s
    # The unit comes from the seat's duties, so a dislodged unit with a way out is found in a retreat phase and a unit that was not
    # dislodged, or one with only a disband, is a stranger (spec 046 D4). In an adjustment phase the subject is a unit (a disband is
    # due) or a free home center the power is owed a build for; anything else is a stranger too (spec 046 D9, D10).
    @duties = Duties.for(@phase.position, @seat.power)
    @unit = @duties.orderable_units.find { |u| u.location.province.to_s == @province }
    @build_province = @duties.build_provinces.find { |province| province == @province } unless @unit
    return stranger!(@game) unless @unit || @build_province

    draft = draft_param
    @step = draft && choices_for(@seat.orders_for(@phase).key?(@province))&.step(draft)
    redirect_to picker_path_for(@phase.number, @province), status: :see_other unless @step
  end

  private

  # The steps of the subject found: a build's one step, or the walk of a unit's order.
  def choices_for(ordered)
    return BuildChoices.new(@phase.position, @seat.power, @build_province, ordered: ordered) if @build_province

    OrderChoices.new(@phase.position, @unit, ordered: ordered)
  end

  # {} when absent, the String-keyed hash when it is one, nil when it is anything else (a string, an array).
  def draft_param
    raw = params[:draft]
    return {} if raw.nil?

    raw.respond_to?(:to_unsafe_h) ? raw.to_unsafe_h : nil
  end
end
