# Whether the instance takes new hosts by invitation only (web/README.md, "Admins and invitations").
# A value that is neither on nor off stops the app, so a typo never leaves an instance open by accident.
module InviteOnly
  VARIABLE = "TRUCEBEARER_INVITE_ONLY".freeze
  ON = %w[ true 1 yes on ].freeze
  OFF = [ "", "false", "0", "no", "off" ].freeze

  # Whether only accounts with host right may create a game (Account#host_right?).
  def self.on?(env = ENV)
    value = env[VARIABLE].to_s.strip.downcase
    return true if ON.include?(value)
    return false if OFF.include?(value)

    raise ArgumentError, "#{VARIABLE} must be true, 1, yes or on, or false, 0, no, off or unset, not #{env[VARIABLE].inspect}"
  end
end
