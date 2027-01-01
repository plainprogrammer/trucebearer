# An email address, an optional display name and its passkeys. Never a password.
class Account < ApplicationRecord
  # Raised when a write meets an account that was deleted after the request read it.
  class Gone < StandardError; end

  # ASCII only, one @, a dotted domain; matched from \A to \z, so a newline anywhere is refused.
  EMAIL_SHAPE = /\A[A-Za-z0-9.!#$%&'*+\/=?^_`{|}~-]+@[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?)+\z/
  # The longest email address an account holds, in characters.
  EMAIL_LIMIT = 254

  # How many passkeys one account may hold.
  PASSKEY_LIMIT = 10

  has_many :sessions, dependent: :delete_all
  has_many :passkeys, dependent: :delete_all
  has_many :claimed_seats, class_name: "Seat", dependent: :nullify # guest seats this account claimed
  # No dependent option: an account that hosts a game cannot be deleted (the foreign key refuses it; the maintainer reassigns the game first with the rake task, docs/behavior/access.md, "Playtest games and claiming").
  has_many :hosted_games, class_name: "Game", foreign_key: :host_account_id, inverse_of: :host_account

  # Whether a game this account hosts, or holds a claimed seat in, was retired. The home page asks it when it has no card to draw, so that it
  # doesn't say there have been no games.
  #
  # @return [Boolean] true when there is such a game
  def retired_games? = hosted_games.retired.exists? || Game.retired.where(id: claimed_seats.select(:game_id)).exists?

  normalizes :name, with: ->(value) { CleanName.call(value) } # the same rules as a game's name (docs/behavior/games-and-joining.md, "The game name")
  normalizes :email, with: ->(value) { Account.normalize_email(value).to_s }
  attribute :webauthn_id, default: -> { SecureRandom.urlsafe_base64(32) } # the passkey user handle: 32 random bytes, never the address
  # No uniqueness validation: the unique index is the rule, so a race between two redemptions is a RecordNotUnique that
  # create_or_find_by! recovers from.
  validates :name, length: { maximum: CleanName::LIMIT }
  validates :email, format: { with: EMAIL_SHAPE }, length: { maximum: EMAIL_LIMIT }

  def can_add_passkey? = passkeys.count < PASSKEY_LIMIT

  # Host right: the account is an admin, accepted an invitation, or has hosted a game. A game taken over from a host who
  # deleted their account does not count, since only admins let hosts in. It does not depend on the instance's setting.
  #
  # @return [Boolean]
  def host_right? = admin? || host_invited_at.present? || has_hosted?

  # Whether this account may create a game on this instance: anyone may unless the instance is invite-only (InviteOnly).
  #
  # @return [Boolean]
  def may_create_games? = !InviteOnly.on? || host_right?

  # Whether taking the invited mark away would take host right away: an invited account that is no admin and has never hosted.
  #
  # @return [Boolean]
  def removable_host_right? = host_invited_at.present? && !admin? && !has_hosted?

  # Every account for which host_right? is true.
  #
  # @return [ActiveRecord::Relation<Account>]
  def self.with_host_right
    hosting = Account.joins(:hosted_games).where(games: { host_by_handover: false })
    where(admin: true).or(where.not(host_invited_at: nil)).or(where(hosted_a_game: true)).or(where(id: hosting.select(:id)))
  end

  # Clears the invited mark in one conditional write, so a game made at the same moment keeps the account's right.
  #
  # @param id [Integer, String] the account
  # @return [Boolean] false when nothing was changed
  def self.remove_host_right(id)
    hosting = Game.where("games.host_account_id = accounts.id").where(host_by_handover: false).arel.exists
    where(id: id, admin: false, hosted_a_game: false).where.not(host_invited_at: nil).where.not(hosting)
      .update_all(host_invited_at: nil, updated_at: Time.current) == 1
  end

  # Marks the account as an admin. Only the admins:add rake task calls this: no page grants it.
  #
  # @return [Boolean] false when it already was one
  def make_admin!
    return false if admin?

    update!(admin: true)
  end

  # Takes the admin mark away and withdraws the invitations this admin sent that nobody has used, so none of them can
  # still let a person in. Only the admins:remove rake task calls this.
  #
  # @return [Integer, nil] how many invitations were withdrawn, or nil when the account is no admin
  def remove_admin!
    return unless admin?

    transaction do
      update!(admin: false)
      Invitation.pending.where(sent_by_id: id).update_all(revoked_at: Time.current)
    end
  end

  # Only spaces are trimmed, so a newline stays in and email_shaped? refuses it. Not a String is no address.
  def self.normalize_email(value) = value.is_a?(String) ? value.gsub(/\A +| +\z/, "").downcase : nil

  def self.email_shaped?(value)
    email = normalize_email(value)
    email.present? && email.length <= EMAIL_LIMIT && email.match?(EMAIL_SHAPE)
  end

  private

  def has_hosted?
    return true if hosted_a_game?

    hosted_games.loaded? ? hosted_games.any? { |game| !game.host_by_handover } : hosted_games.exists?(host_by_handover: false)
  end
end
