# The status list: a persistent polite live region around the rows. A stream message morphs the inside of this element, so the
# element itself is never replaced and only a row whose text changed is announced.
module SeatStatusHelper
  def seat_status(statuses, id: "seat-status")
    tag.ul(render("shared/seat_status", statuses: statuses), id: id, class: "seat-status", aria: { live: "polite" })
  end

  # A row's one word. "Nothing to do" when the power is idle, else "Submitted" when it has submitted, else "Absent" when nobody
  # holds it, else "Not submitted".
  def seat_status_word(status)
    if status.idle then "Nothing to do"
    elsif status.submitted then "Submitted"
    elsif status.absent then "Absent"
    else "Not submitted"
    end
  end

  # The seven rows as one string, which the turn block keeps to tell a change of the list from a catch-up.
  def seat_status_rows(statuses) = statuses.map { |status| "#{status.power}:#{seat_status_word(status)}" }.join("|")
end
