# An email address, an optional display name and its passkeys. Never a password.
class Account < ApplicationRecord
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

  # Only spaces are trimmed, so a newline stays in and email_shaped? refuses it. Not a String is no address.
  def self.normalize_email(value) = value.is_a?(String) ? value.gsub(/\A +| +\z/, "").downcase : nil

  def self.email_shaped?(value)
    email = normalize_email(value)
    email.present? && email.length <= EMAIL_LIMIT && email.match?(EMAIL_SHAPE)
  end
end
