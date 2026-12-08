# One passkey of an account, and the only model that names the WebAuthn gem. The ceremonies use the gem's relying
# party object, which holds no global state, so nothing is shared between threads. Anything a hand-made request can make the gem or
# the encoding raise becomes nil, so it is a refusal and never a 500.
class Passkey < ApplicationRecord
  LABEL_LIMIT = CleanName::LIMIT # characters, counted after cleaning; the passkeys_label_is_1_to_40 check says the same

  belongs_to :account

  # A label is cleaned as a game's and an account's name are (docs/behavior/games-and-joining.md, "The game name"). No label, or one with
  # nothing visible in it, is the default.
  normalizes :label, with: ->(value) { CleanName.call(value) }
  validates :label, length: { maximum: LABEL_LIMIT }
  before_validation :fill_label

  # A hand-made credential must at least have the shape the browser's toJSON() gives, before the gem sees it.
  def self.credential_shape?(credential)
    credential.is_a?(Hash) && %w[ id rawId type ].all? { |key| credential[key].is_a?(String) } && credential["response"].is_a?(Hash)
  end

  def self.registration_options(account, relying_party:)
    relying_party.options_for_registration(
      user: { id: account.webauthn_id, name: account.email, display_name: account.name.presence || account.email },
      exclude: account.passkeys.pluck(:external_id),
      authenticator_selection: { resident_key: "required", user_verification: "required" },
      attestation: "none"
    )
  end

  # The new Passkey, or nil. The account's cap, a duplicate credential and every verification failure are all nil.
  def self.register!(account:, response:, challenge:, relying_party:)
    return unless credential_shape?(response)

    credential = relying_party.verify_registration(response, challenge, user_verification: true)
    return unless credential && !exists?(external_id: credential.id)

    # The cap is checked in the transaction that inserts, so two registrations at once cannot both take the last place.
    transaction do
      next unless account.can_add_passkey?

      account.passkeys.create!(external_id: credential.id, public_key: credential.public_key, sign_count: credential.sign_count)
    end
  rescue ActiveRecord::RecordNotUnique
    nil
  rescue StandardError => error
    refuse(error)
  end

  # Discoverable sign-in: no account named, no credential listed.
  def self.authentication_options(relying_party:)
    relying_party.options_for_authentication(user_verification: "required")
  end

  # The account that owns the passkey the assertion proves, or nil. The gem checks the signature, the origin, the relying-party id,
  # the challenge, user verification and the sign count (a count of zero twice is fine; otherwise the new one must be higher).
  def self.authenticate(response:, challenge:, relying_party:)
    return unless credential_shape?(response)

    passkey = nil
    credential = relying_party.verify_authentication(response, challenge, user_verification: true) do |presented|
      passkey = find_by!(external_id: presented.id)
    end
    return unless credential

    credential = credential.first if credential.is_a?(Array)
    return if credential.user_handle.present? && credential.user_handle != passkey.account.webauthn_id

    passkey.update!(sign_count: credential.sign_count, last_used_at: Time.current)
    passkey.account
  rescue StandardError => error
    refuse(error)
  end

  # A day as the table reads it, "30 Nov 2026", in the zone the instance names.
  def self.day_text(time) = time.in_time_zone(ApplicationController.helpers.table_zone).strftime("%-d %b %Y")

  def self.default_label(time) = "Added #{day_text(time)}"

  def added_text = self.class.day_text(created_at)

  def default_label = self.class.default_label(created_at)

  # Whether the label is anything but the default. It compares with the computed default, never with the look of the text, so a typed
  # "Added ..." date cannot pass for the real one.
  def named? = created_at.present? && label != default_label

  def self.refuse(error)
    Rails.logger.info("Passkey ceremony refused: #{error.class}")
    nil
  end
  private_class_method :refuse

  private

  # The time is pinned here so the label's day and created_at can never fall on different sides of midnight.
  def fill_label
    self.created_at ||= Time.current
    self.label = default_label if label.nil?
  end
end
