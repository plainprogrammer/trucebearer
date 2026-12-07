# Adding, renaming and removing the passkeys of the signed-in account.
class PasskeysController < ApplicationController
  include PasskeyCeremonies

  before_action :no_store
  rate_limit to: 20, within: 3.minutes, scope: :passkey_json, by: -> { client_key }, with: -> { too_many_json }, only: %i[options create]
  before_action :require_account
  before_action :find_passkey, only: %i[remove destroy rename update]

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

  def rename
    @name = @passkey.label
  end

  # Sets the label, or restores the default for no name. Only the name is read: the passkey is the account's own, whatever is posted.
  def update
    name = CleanName.call(params[:name])
    return name_too_long(name) if name && name.length > CleanName::LIMIT

    @passkey.update!(label: name)
    redirect_to account_path, status: :see_other
  end

  # A lost phone may still be signed in, so removing a passkey ends every other session of the account.
  def destroy
    @passkey.destroy
    Current.account.sessions.where.not(id: Current.session.id).delete_all
    redirect_to account_path, status: :see_other
  end

  private

  def find_passkey = @passkey = Current.account.passkeys.find(params[:id])

  def name_too_long(name)
    @name = name.first(CleanName::LIMIT) # the person's own text back, cut so a huge post is not echoed
    @name_error = "Keep the name to #{CleanName::LIMIT} characters or fewer."
    render :rename, status: :unprocessable_content
  end
end
