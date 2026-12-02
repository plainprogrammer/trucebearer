# The instance passphrase (docs/behavior/games-and-joining.md, "Creating a game"). It lives in the environment, never on screen.
module Passphrase
  # The environment variable that holds the instance passphrase.
  ENV_NAME = "TRUCEBEARER_PASSPHRASE"

  # The passphrase the instance expects, or an empty string when none is set.
  #
  # @return [String]
  def self.expected = ENV[ENV_NAME].to_s

  def self.configured? = expected.present?

  # Both sides are digested first, so the time does not depend on the guess's length or how much of it is right.
  # A missing guess is the digest of an empty string and goes through the same comparison.
  def self.correct?(guess)
    ActiveSupport::SecurityUtils.secure_compare(Token.digest(guess), Token.digest(expected))
  end
end
