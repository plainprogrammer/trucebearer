# One issued sign-in: a signed token for the link and an 8 digit code to type, both single use.
# Neither is stored in the clear: the token by its SHA-256 digest, the code by an HMAC keyed from secret_key_base.
class SignInLink < ApplicationRecord
  LIFETIME = 15.minutes
  CODE_DIGITS = 8
  DAILY_CAP = 20
  WRONG_TRIES_PER_DAY = 10 # per address, summed over its rows created in the last 24 hours

  # The token is a signed message that carries the row's id and its expiry. Its fingerprint is the consumed time, so the token of
  # a consumed row stops verifying.
  generates_token_for(:sign_in, expires_in: LIFETIME) { consumed_at }

  scope :live, -> { where(consumed_at: nil).where("expires_at > ?", Time.current) }

  # Returns [row, token, code]; the code is nil, and the row has none, for the rake task. Rows older than a day go first, so no
  # job is needed. The row is inserted first because the token carries its id.
  def self.issue!(email, with_code: true)
    where(created_at: ...24.hours.ago).delete_all
    transaction do
      row = create!(email: email, expires_at: LIFETIME.from_now)
      token = row.generate_token_for(:sign_in)
      code = with_code ? format("%0#{CODE_DIGITS}d", SecureRandom.random_number(10**CODE_DIGITS)) : nil
      row.update!(token_digest: Token.digest(token), code_digest: code && digest_code(code))
      [ row, token, code ]
    end
  end

  def self.digest_code(code)
    OpenSSL::HMAC.hexdigest("SHA256", Rails.application.key_generator.generate_key("sign-in code", 32), code.to_s)
  end

  # The row, consumed, or nil: the token must verify, name a live row and be the one that was issued, and this call must win the
  # one atomic update.
  def self.redeem_token(token)
    row = find_by_token_for(:sign_in, token.to_s)
    return unless row&.token_digest && ActiveSupport::SecurityUtils.secure_compare(Token.digest(token), row.token_digest)

    row.consume!
  end

  # Sets the consumed time only if the row is still unconsumed and unexpired. Of two racing callers exactly one wins.
  def consume!
    self.class.live.where(id: id).update_all(consumed_at: Time.current) == 1 ? self : nil
  end

  # A typed code against the rows the browser's pending cookie lists. Returns the consumed row, or :unknown (no live row listed),
  # :refused (the address has used up its wrong tries for the day) or :wrong. The count, the check and the increment of a wrong try
  # are one write transaction, so parallel guesses cannot pass the cap.
  def self.redeem_code(ids, typed)
    transaction { attempt_code(ids, typed.to_s.delete(" -")) }
  end

  def self.attempt_code(ids, code)
    rows = live.where(id: ids).order(:created_at).to_a
    newest = rows.last
    return :unknown unless newest

    rows = rows.select { |row| row.email == newest.email } # one address per attempt, whatever the cookie lists
    return :refused if where(email: newest.email, created_at: 24.hours.ago..).sum(:failed_attempts) >= WRONG_TRIES_PER_DAY

    digest = digest_code(code) if code.match?(/\A\d{#{CODE_DIGITS}}\z/)
    match = digest && rows.find { |row| row.code_digest && ActiveSupport::SecurityUtils.secure_compare(digest, row.code_digest) }
    return match.consume! || :wrong if match

    newest.increment!(:failed_attempts)
    :wrong
  end
  private_class_method :attempt_code

  # [account, made_now]. Two links for one new address redeemed at once make one account, not an error.
  def self.account_for(email)
    existing = Account.find_by(email: email)
    return [ existing, false ] if existing

    account = Account.create_or_find_by!(email: email) # a RecordNotUnique from a race is rescued by the finder
    [ account, account.previously_new_record? ]
  end

  # The 20 a day (docs/behavior/access.md, "Accounts and signing in"), counted from the rows so a cleared cache cannot reset it. Rows made by the rake task have no code and count
  # toward nothing.
  def self.over_daily_cap?(email)
    where(email: email, created_at: 24.hours.ago..).where.not(code_digest: nil).count >= DAILY_CAP
  end
end
