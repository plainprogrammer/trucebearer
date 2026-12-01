# "Send again": a new link and code for the address of this browser's pending row, never for an address typed into a field
# (spec 042 D5, D6). It counts toward the same limits as asking.
class SignInAgainsController < ApplicationController
  include SignInPending

  before_action :no_store
  rate_limit to: 10, within: 3.minutes, scope: :sign_in_email_client, by: -> { client_key }, with: -> { too_many_tries }, only: :create
  rate_limit to: 5, within: 15.minutes, scope: :sign_in_email_address, by: -> { address_key }, with: -> { too_many_tries }, only: :create

  def create
    return redirect_to(sign_in_path, status: :see_other) unless pending_email
    return too_many_tries if SignInLink.over_daily_cap?(pending_email)

    remember_pending(SignInDelivery.call(pending_email, request: request))
    redirect_to sign_in_check_path, status: :see_other
  end

  private

  # The address of the newest row the cookie lists, live or not.
  def pending_email = @pending_email ||= SignInLink.find_by(id: pending_ids.last)&.email

  # A digest, never the address; the same key the request for a link uses, so the buckets are shared.
  def address_key = Digest::SHA256.hexdigest(pending_email.to_s)
end
