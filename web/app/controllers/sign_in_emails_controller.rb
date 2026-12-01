# Asking for a link (spec 042 D2, D6, D10). It never looks an account up, so the answer is the same for an address that has one and
# one that has not; the only visible difference is the form again for what is not an email address.
class SignInEmailsController < ApplicationController
  include SignInPending

  before_action :no_store
  rate_limit to: 10, within: 3.minutes, scope: :sign_in_email_client, by: -> { client_key }, with: -> { too_many_tries }, only: :create
  rate_limit to: 5, within: 15.minutes, scope: :sign_in_email_address, by: -> { address_key }, with: -> { too_many_tries }, only: :create

  def create
    email = Account.normalize_email(params[:email])
    return invalid_email unless Account.email_shaped?(email)
    return too_many_tries if SignInLink.over_daily_cap?(email)

    remember_pending(SignInDelivery.call(email, request: request))
    redirect_to sign_in_check_path, status: :see_other
  end

  private

  # The cache key holds a digest, never the address.
  def address_key = Digest::SHA256.hexdigest(Account.normalize_email(params[:email]).to_s)

  def invalid_email
    @error = "Enter an email address like you@example.org."
    @email = params[:email].is_a?(String) ? params[:email].first(Account::EMAIL_LIMIT) : nil
    render "sign_ins/show", status: :unprocessable_content
  end
end
