# Random tokens and their digests. A token is 24 bytes from SecureRandom, 192 bits.
# Only the SHA-256 digest is ever stored. Both sides of a comparison are digests, so they have one
# length and secure_compare does not leak one.
module Token
  # How many random bytes a token is made of (192 bits).
  BYTES = 24

  # Makes a new random token.
  #
  # @return [String] 32 URL-safe characters
  def self.generate = SecureRandom.urlsafe_base64(BYTES)

  # The SHA-256 digest of a value, which is all that is ever stored of a token.
  #
  # @param value [Object] converted with to_s
  # @return [String] 64 hex characters
  def self.digest(value) = OpenSSL::Digest::SHA256.hexdigest(value.to_s)

  def self.match?(token, stored_digest)
    ActiveSupport::SecurityUtils.secure_compare(digest(token), stored_digest.to_s)
  end
end
