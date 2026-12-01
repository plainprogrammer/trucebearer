# The account page: the email, the name, the passkeys, sign-out (spec 042 D1, D9). Signed-in only.
class AccountsController < ApplicationController
  before_action :no_store
  before_action :require_account

  def show
    @passkeys = Current.account.passkeys.order(:created_at, :id)
  end
end
