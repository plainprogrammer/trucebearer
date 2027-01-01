# An admin's offer of host right, held as the digest of a single-use token. The first account that accepts it gets the right;
# after that, after LIFETIME, or once an admin withdraws it, it lets nobody in.
class Invitation < ApplicationRecord
  LIFETIME = 14.days # the pages and the email take their "14 days" from here
  KEEP_FINISHED = 30.days # how long a used, withdrawn or expired record, address and all, is kept

  belongs_to :sent_by, class_name: "Account", optional: true # none once the admin who sent a used one deleted their account
  belongs_to :redeemed_by, class_name: "Account", optional: true

  normalizes :email, with: ->(value) { Account.normalize_email(value) }
  validates :email, format: { with: Account::EMAIL_SHAPE }, length: { maximum: Account::EMAIL_LIMIT }, allow_nil: true

  scope :pending, -> { where(redeemed_at: nil, revoked_at: nil).where("invitations.expires_at > ?", Time.current) }
  scope :finished, -> { where.not(redeemed_at: nil).or(where.not(revoked_at: nil)).or(where(expires_at: ..Time.current)) }

  # Returns [row, token], or nil when the sender is no admin any more: the mark is read again in the transaction that writes
  # the row, because admins:remove withdraws only the rows there are when it runs. Only the digest is stored. Old finished
  # rows go too, so an instance with no job queue sheds them.
  def self.make!(sent_by:, email: nil)
    delete_finished
    token = Token.generate
    row = transaction do
      next unless Account.uncached { Account.where(id: sent_by.id, admin: true).exists? }

      create!(sent_by: sent_by, email: email, token_digest: Token.digest(token), expires_at: LIFETIME.from_now)
    end
    [ row, token ] if row
  end

  # nil for anything that is not the token of a row there is, so a caller cannot tell the cases apart.
  def self.find_by_token(value)
    find_by(token_digest: Token.digest(value)) if value.is_a?(String) && value.present?
  end

  # Deletes the records finished longer ago than KEEP_FINISHED. A pending one has an end still to come, so it never matches.
  def self.delete_finished = where("COALESCE(redeemed_at, revoked_at, expires_at) < ?", KEEP_FINISHED.ago).delete_all

  # Removes or empties every row that names an account or its address (docs/behavior/access.md, "Deleting an account"), in
  # this order: the ones it used, with the right they gave; the unused ones it sent, and the sender of the used ones; the
  # unused ones holding the address, and the address of the used ones. With no account, only the address is looked for.
  #
  # @param email [String] the normalized address
  # @param account_id [Integer, nil]
  # @return [Integer] how many rows were removed or changed
  def self.forget!(email:, account_id: nil)
    count = 0
    if account_id
      count += where(redeemed_by_id: account_id).delete_all
      count += where(sent_by_id: account_id, redeemed_at: nil).delete_all
      count += where(sent_by_id: account_id).update_all(sent_by_id: nil)
    end
    count += where(email: email, redeemed_at: nil).delete_all
    count + where(email: email).update_all(email: nil)
  end

  def state
    return :used if redeemed_at
    return :withdrawn if revoked_at
    return :expired if expires_at <= Time.current

    :pending
  end

  # When the record stopped letting anyone in, or nil while it is pending.
  def finished_at = redeemed_at || revoked_at || (expires_at if state == :expired)

  # Gives the account host right, once. The row is taken by one conditional write, so of two accepts exactly one wins, and an
  # account that already has the right leaves the invitation for someone else. Both rows are read again inside the
  # transaction: what the request read earlier may be stale.
  #
  # Returns :accepted, :already_able, :used, :withdrawn, :expired, or :unknown for a record deleted since it was read.
  # Raises Account::Gone when the account was deleted since the request read it.
  def accept!(account)
    transaction do
      raise Account::Gone unless Account.uncached { Account.exists?(account.id) }

      next :unknown unless self.class.uncached { self.class.exists?(id) }

      reload
      next state unless state == :pending

      account.reload
      next :already_able if account.host_right?

      now = Time.current
      next reload.state unless self.class.pending.where(id: id).update_all(redeemed_at: now, redeemed_by_id: account.id) == 1

      account.update_columns(host_invited_at: now, updated_at: now)
      reload
      :accepted
    end
  end

  # One conditional write: true when it was pending.
  def withdraw! = self.class.pending.where(id: id).update_all(revoked_at: Time.current) == 1

  # A pending record is never deleted: its link would stop working with nothing to show why.
  def delete_finished! = self.class.finished.where(id: id).delete_all == 1
end
