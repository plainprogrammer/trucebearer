# Sets or clears the instance passphrase around a block, for every kind of spec (spec 043 D2): with one set the new-game form asks
# for it and a post must send it; without one the form hides the field and a post's passphrase is ignored.
module Passphrases
  PASSPHRASE = "open sesame".freeze

  def with_passphrase(value = PASSPHRASE) = with_env_passphrase(value) { yield }

  def without_passphrase = with_env_passphrase(nil) { yield }

  private

  def with_env_passphrase(value)
    original = ENV["TRUCEBEARER_PASSPHRASE"]
    value ? ENV["TRUCEBEARER_PASSPHRASE"] = value : ENV.delete("TRUCEBEARER_PASSPHRASE")
    yield
  ensure
    original ? ENV["TRUCEBEARER_PASSPHRASE"] = original : ENV.delete("TRUCEBEARER_PASSPHRASE")
  end
end

RSpec.configure { |config| config.include Passphrases }
