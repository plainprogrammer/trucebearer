# The sentence above the results of a phase that was revealed again (spec 047 D11): when the host reopened it and when it was revealed again,
# and what the correction changed. It reads PhaseResults and nothing else, so it shows no replaced result.
module ChangedMarkerHelper
  def changed_marker_sentence(results)
    changed = results.changed_count
    taken_out = results.taken_out_count
    parts = []
    parts << "#{changed} #{changed == 1 ? 'result' : 'results'} changed." if changed.positive?
    parts << "#{taken_out} #{taken_out == 1 ? 'order was' : 'orders were'} taken out." if taken_out.positive?
    parts << "Nothing changed." if parts.empty?
    safe_join([ "The host reopened this phase at ", table_time(results.reopening.created_at), " and revealed it again at ",
                table_time(results.phase.revealed_at), ". ", parts.join(" ") ])
  end
end
