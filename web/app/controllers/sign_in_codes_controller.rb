# Typing the code from the email (spec 042 D4, D5). It works only from the browser that asked: the pending cookie names the rows.
# A wrong code, a refused one and one from a browser that did not ask all give the same answer.
class SignInCodesController < ApplicationController
  include SignInPending

  before_action :no_store
  rate_limit to: 10, within: 3.minutes, scope: :sign_in_code_client, by: -> { client_key }, with: -> { too_many_tries }, only: :create

  def create
    made = nil
    result = nil
    SignInLink.transaction do
      result = SignInLink.redeem_code(pending_ids, params[:sign_in_code])
      next unless result.is_a?(SignInLink)

      account, made = SignInLink.account_for(result.email)
      start_session_for(account)
    end
    return redirect_to(made ? new_account_passkey_path : root_path, status: :see_other) if result.is_a?(SignInLink)

    @row = pending_rows.live.last
    @error = "That code didn't work."
    render "sign_in_checks/show", status: :unprocessable_content
  end
end
