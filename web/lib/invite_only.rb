# Whether the instance takes new hosts by invitation only (web/README.md, "Admins and invitations").
# A value that is neither on nor off stops the app, so a typo never leaves an instance open by accident.
module InviteOnly
  VARIABLE = "TRUCEBEARER_INVITE_ONLY".freeze
  ON = %w[ true 1 yes on ].freeze
  OFF = [ "", "false", "0", "no", "off" ].freeze

  def self.on?(env = ENV) = raise(NotImplementedError)
end
