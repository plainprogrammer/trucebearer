# The challenge of one passkey ceremony, kept on the server and spent by one delete (spec 042 D3). It is made for a purpose
# (registering or signing in) and, for registering, for the account that asked. The browser holds only a random nonce, in an
# encrypted cookie; the row holds the nonce's digest. This file does not name the gem: the ceremonies live in Passkey and
# PasskeyCeremonies.
class PasskeyChallenge < ApplicationRecord
  LIFETIME = 5.minutes

  # Returns the nonce for the browser. Expired rows go first, so no job is needed.
  def self.issue!(purpose:, challenge:, account_id: nil)
    where(expires_at: ...Time.current).delete_all
    nonce = SecureRandom.urlsafe_base64(24)
    create!(nonce_digest: Token.digest(nonce), purpose: purpose, account_id: account_id, challenge: challenge, expires_at: LIFETIME.from_now)
    nonce
  end

  # The challenge, once. The one delete must report one row, so of two racing requests only one gets it. A request for the wrong
  # purpose or account gets nothing and leaves the row for its owner.
  def self.consume(nonce, purpose:, account_id: nil)
    return if nonce.blank?

    row = find_by(nonce_digest: Token.digest(nonce.to_s), purpose: purpose, account_id: account_id)
    return unless row && row.expires_at > Time.current

    row.challenge if where(id: row.id).delete_all == 1
  end
end
