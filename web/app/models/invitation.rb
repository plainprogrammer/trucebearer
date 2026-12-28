# An admin's offer of host right, held as the digest of a single-use token.
class Invitation < ApplicationRecord
  LIFETIME = 14.days
  KEEP_FINISHED = 30.days

  scope :pending, -> { where(redeemed_at: nil, revoked_at: nil).where("invitations.expires_at > ?", Time.current) }

  def self.make!(sent_by:, email: nil) = raise(NotImplementedError)
  def self.find_by_token(value) = raise(NotImplementedError)
  def state = raise(NotImplementedError)
  def accept!(account) = raise(NotImplementedError)
end
