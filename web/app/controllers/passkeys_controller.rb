# Adding, listing and removing the passkeys of the signed-in account (spec 042 D3, D9).
class PasskeysController < ApplicationController
  include PasskeyCeremonies

  before_action :no_store
  rate_limit to: 20, within: 3.minutes, scope: :passkey_json, by: -> { client_key }, with: -> { too_many_json }, only: %i[options create]
  before_action :require_account
  before_action :find_passkey, only: %i[remove destroy]

  def new; end

  def options
    start_ceremony("register", Passkey.registration_options(Current.account, relying_party: relying_party), account: Current.account)
  end

  def create
    challenge = finish_ceremony("register", account: Current.account)
    passkey = challenge && Passkey.register!(account: Current.account, response: credential_params, challenge: challenge, relying_party: relying_party)
    return refused unless passkey

    render json: { redirect: account_path }
  end

  def remove; end

  # A lost phone may still be signed in, so removing a passkey ends every other session of the account (D9).
  def destroy
    @passkey.destroy
    Current.account.sessions.where.not(id: Current.session.id).delete_all
    redirect_to account_path, status: :see_other
  end

  private

  def find_passkey = @passkey = Current.account.passkeys.find(params[:id])
end
