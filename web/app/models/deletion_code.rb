# The code a person types to delete their account (docs/behavior/access.md, "Deleting an account"). It is kept as an HMAC
# keyed from secret_key_base. A right code is not spent by being checked: the deletion it allows removes the row with the
# account, so a deletion that is refused leaves the code working.
class DeletionCode < ApplicationRecord
  # How long a code works.
  LIFETIME = 15.minutes
  # How many digits a code has.
  CODE_DIGITS = 8
  # How many codes one account may be sent in a day.
  DAILY_CAP = 20
  # How many wrong codes one account may type in a day, summed over its codes.
  WRONG_TRIES_PER_DAY = 10

  belongs_to :account

  # Rows that have not expired.
  scope :live, -> { where("expires_at > ?", Time.current) }

  # Makes a code for an account. Rows older than a day go first, so no job is needed.
  #
  # @param account [Account] the account asking
  # @return [Array(DeletionCode, String)] the row and the code, which is stored nowhere
  # @raise [ActiveRecord::InvalidForeignKey] when the account has been deleted
  def self.issue!(account)
    where(created_at: ...24.hours.ago).delete_all
    code = format("%0#{CODE_DIGITS}d", SecureRandom.random_number(10**CODE_DIGITS))
    [ create!(account: account, code_digest: digest(code), expires_at: LIFETIME.from_now), code ]
  end

  # Whether the account has had its codes for the day. Counted from the rows, so a cleared cache can't reset it.
  #
  # @param account [Account] the account
  # @return [Boolean]
  def self.over_daily_cap?(account) = where(account_id: account.id, created_at: 24.hours.ago..).count >= DAILY_CAP

  # @param account [Account] the account
  # @return [Boolean] whether a code sent to it has not expired
  def self.live?(account) = live.where(account_id: account.id).exists?

  # Whether the account's wrong tries for the day are used up, which stops every code.
  #
  # @param account [Account] the account
  # @return [Boolean]
  def self.spent?(account) = where(account_id: account.id, created_at: 24.hours.ago..).sum(:failed_attempts) >= WRONG_TRIES_PER_DAY

  # Whether the typed text is one of the account's live codes. A wrong one counts. The check and the count are one write
  # transaction, so guesses made at once can't pass the day's limit, and it reads past the query cache.
  #
  # @param account [Account] the account typing it
  # @param typed [Object] what arrived; spaces and hyphens are ignored
  # @return [Boolean] false also once the day's tries are used up
  # @raise [Account::Gone] when the account has been deleted, which took its codes: that is not a wrong code
  def self.right?(account, typed)
    uncached { transaction { attempt(account, typed.to_s.delete(" -")) } }
  end

  def self.attempt(account, code)
    raise Account::Gone unless Account.uncached { Account.exists?(account.id) }
    return false if spent?(account)

    rows = live.where(account_id: account.id).order(:created_at, :id).to_a
    typed = digest(code) if code.match?(/\A\d{#{CODE_DIGITS}}\z/)
    return true if typed && rows.any? { |row| ActiveSupport::SecurityUtils.secure_compare(typed, row.code_digest) }

    rows.last&.increment!(:failed_attempts)
    false
  end

  def self.digest(code)
    OpenSSL::HMAC.hexdigest("SHA256", Rails.application.key_generator.generate_key("account deletion code", 32), code.to_s)
  end
  private_class_method :attempt, :digest
end
