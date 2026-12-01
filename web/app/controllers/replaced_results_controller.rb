# The results a reopening replaced, for the host's reading view or a seat's (spec 050 D9). They were public once, so anyone who can read the history can read
# them; an open phase, a number that is not plain, a missing reopening and anyone else get the stranger response, and the no-store header is set after that check.
class ReplacedResultsController < ApplicationController
  include ReadingAccess

  before_action :require_reader
  before_action :find_record_or_stranger
  before_action :no_store

  def show
    @results = PhaseResults.new(@phase, replaced: @record)
  end

  private

  # The number is plain and short: a long one would overflow the bind and be a 500, not the stranger response (spec 050 AC-6.3). The record is reached
  # through Phase, so no controller names the reopening table.
  def find_record_or_stranger
    @phase = find_phase(@game)
    index = params[:reopening].to_s.match?(/\A[1-9]\d{0,8}\z/) ? params[:reopening].to_i : nil
    @record = @phase && !@phase.open? && index && @phase.replaced_by(index)
    stranger!(@game) unless @record
  end
end
