# The browser that asked for a sign-in link remembers which rows it asked for, in an encrypted cookie that lists the ids of rows of
# one address (spec 042 D5). The typed code works only from this browser; the link works from any.
module SignInPending
  extend ActiveSupport::Concern

  PENDING_COOKIE = :sign_in_pending
  KEPT = 5

  private

  def remember_pending(row)
    newest = SignInLink.find_by(id: pending_ids.last)
    ids = newest&.email == row.email ? pending_ids + [ row.id ] : [ row.id ] # a different address replaces the list
    cookies.encrypted[PENDING_COOKIE] = {
      value: ids.last(KEPT), expires: SignInLink::LIFETIME.from_now, httponly: true, same_site: :lax,
      secure: !!(Rails.configuration.force_ssl || Rails.env.production?)
    }
  end

  # Ids only: a cookie that is missing, tampered with or the wrong shape lists none.
  def pending_ids = Array(cookies.encrypted[PENDING_COOKIE]).grep(Integer).last(KEPT)

  def pending_rows = SignInLink.where(id: pending_ids).order(:created_at)
end
