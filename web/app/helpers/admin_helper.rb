# What the admin pages write in words.
module AdminHelper
  # How the account got host right: the first of these that applies.
  def account_host_ground(account)
    return "Admin" if account.admin?
    return safe_join([ "Invited ", table_date(account.host_invited_at) ]) if account.host_invited_at

    "Has hosted"
  end

  # A retired game may still hold an unrevealed phase, so it is asked first. Otherwise a game with a phase still open is
  # being played, and with none it is over.
  def admin_game_state(game, phase)
    return "Retired" if game.retired?

    phase&.open? ? "Open" : "Over"
  end

  # The invitation's state with its date: when it expires, or when it stopped letting anyone in and who used it.
  def invitation_state_line(invitation)
    case invitation.state
    when :pending then safe_join([ "Pending. Expires ", table_date(invitation.expires_at), "." ])
    when :used then safe_join([ "Used ", table_date(invitation.redeemed_at), " by ", invitation.redeemed_by&.email || "a deleted account", "." ])
    when :withdrawn then safe_join([ "Withdrawn ", table_date(invitation.revoked_at), "." ])
    when :expired then safe_join([ "Expired ", table_date(invitation.expires_at), "." ])
    end
  end
end
