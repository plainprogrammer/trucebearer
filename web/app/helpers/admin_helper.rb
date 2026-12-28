# What the admin pages write in words.
module AdminHelper
  # A date in the table's zone, as a game card writes one.
  def admin_date(time) = tag.time(time.in_time_zone(table_zone).strftime("%-d %b %Y"), datetime: time.utc.iso8601)

  # How the account got host right: the first of these that applies.
  def account_host_ground(account)
    return "Admin" if account.admin?
    return safe_join([ "Invited ", admin_date(account.host_invited_at) ]) if account.host_invited_at

    "Has hosted"
  end

  # A game with a phase still open is being played; with none it is over.
  def admin_game_state(phase) = phase&.open? ? "Open" : "Over"

  # The invitation's state with its date: when it expires, or when it stopped letting anyone in and who used it.
  def invitation_state_line(invitation)
    case invitation.state
    when :pending then safe_join([ "Pending. Expires ", admin_date(invitation.expires_at), "." ])
    when :used then safe_join([ "Used ", admin_date(invitation.redeemed_at), " by ", invitation.redeemed_by.email, "." ])
    when :withdrawn then safe_join([ "Withdrawn ", admin_date(invitation.revoked_at), "." ])
    when :expired then safe_join([ "Expired ", admin_date(invitation.expires_at), "." ])
    end
  end
end
