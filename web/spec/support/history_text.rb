# What a screen reader reads of a node of the history page (spec 050 AC-2.9): its text with everything marked aria-hidden left out, as the
# power chip is, so a row is checked as the one sentence it is.
module HistoryText
  def reading_text(node)
    copy = node.dup
    copy.css("[aria-hidden=true]").each(&:remove)
    copy.text.squish
  end
end
