# One signed-in browser: a row holding the digest of a random token, and the cookie holds the token (spec 042 D7).
class Session < ApplicationRecord
  LIFETIME = 30.days   # from the last use
  TOUCH_EVERY = 1.hour # the row is written at most this often

  belongs_to :account

  # Returns [row, token]. The account's expired rows go too, so no job is needed.
  def self.start(account)
    account.sessions.where(last_seen_at: ...LIFETIME.ago).delete_all
    token = Token.generate
    [ create!(account: account, token_digest: Token.digest(token), last_seen_at: Time.current), token ]
  end

  def self.find_live(token)
    return if token.blank?

    row = find_by(token_digest: Token.digest(token.to_s))
    row if row && row.last_seen_at > LIFETIME.ago
  end

  def touch_if_stale!
    update_columns(last_seen_at: Time.current) if last_seen_at < TOUCH_EVERY.ago
  end
end
