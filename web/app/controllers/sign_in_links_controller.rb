# The link of the email: a page that names the address and a button that spends the link (spec 042 D5). Opening the link changes
# nothing, because mail scanners and previewers open links before the person does.
class SignInLinksController < ApplicationController
  before_action :no_store

  def show
    row = SignInLink.find_by_token_for(:sign_in, params[:token].to_s)
    return invalid unless row&.token_digest && row.consumed_at.nil? && row.expires_at > Time.current && issued?(row)

    @email = row.email
    @token = params[:token].to_s
  end

  # Consuming the row, making the account when there is none, and starting the session are one transaction.
  def create
    made = nil
    SignInLink.transaction do
      row = SignInLink.redeem_token(params[:token])
      return invalid unless row

      account, made = SignInLink.account_for(row.email)
      start_session_for(account)
    end
    redirect_to(made ? new_account_passkey_path : root_path, status: :see_other)
  end

  private

  def issued?(row) = ActiveSupport::SecurityUtils.secure_compare(Token.digest(params[:token].to_s), row.token_digest)

  def invalid
    render :invalid, status: :unprocessable_content
  end
end
