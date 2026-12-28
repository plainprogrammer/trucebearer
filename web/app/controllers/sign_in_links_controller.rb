# The link of the email: a page that names the address and a button that spends the link. Opening the link changes
# nothing, because mail scanners and previewers open links before the person does.
class SignInLinksController < ApplicationController
  include SignInPending

  before_action :no_store

  def show
    row = SignInLink.find_by_token_for(:sign_in, params[:token].to_s)
    return invalid unless row&.token_digest && row.consumed_at.nil? && row.expires_at > Time.current && issued?(row)

    @email = row.email
    @token = params[:token].to_s
    # Whoever asked from somewhere else may want to type the code there, which the button would spend.
    @elsewhere = row.code_digest.present? && !pending_ids.include?(row.id)
  end

  # Consuming the row, making the account when there is none, and starting the session are one transaction.
  def create
    return invalid unless SignInLink.find_by_token_for(:sign_in, params[:token].to_s) # a junk token never takes the write lock

    made = nil
    redeemed = SignInLink.transaction do
      row = SignInLink.redeem_token(params[:token])
      next false unless row

      account, made = SignInLink.account_for(row.email)
      start_session_for(account)
      true
    end
    return invalid unless redeemed # rendered outside the transaction, so no page is drawn while the write lock is held

    redirect_to(landing_path(made), status: :see_other)
  end

  private

  def issued?(row) = ActiveSupport::SecurityUtils.secure_compare(Token.digest(params[:token].to_s), row.token_digest)

  def invalid
    render :invalid, status: :unprocessable_content
  end
end
