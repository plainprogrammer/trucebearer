# Signing in with a passkey, with no email typed (spec 042 D3). Two JSON routes: the options and a challenge, then the assertion.
class PasskeySignInsController < ApplicationController
  include PasskeyCeremonies

  before_action :no_store
  rate_limit to: 20, within: 3.minutes, scope: :passkey_json, by: -> { client_key }, with: -> { too_many_json }

  def options
    start_ceremony("sign_in", Passkey.authentication_options(relying_party: relying_party))
  end

  def create
    challenge = finish_ceremony("sign_in")
    account = challenge && Passkey.authenticate(response: credential_params, challenge: challenge, relying_party: relying_party)
    return refused unless account

    start_session_for(account)
    render json: { redirect: take_return || root_path }
  end
end
