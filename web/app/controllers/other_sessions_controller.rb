# "Sign out of other devices": every other session of the account ends and this one stays (spec 042 D7, D9).
class OtherSessionsController < ApplicationController
  before_action :no_store
  before_action :require_account

  def destroy
    Current.account.sessions.where.not(id: Current.session.id).delete_all
    redirect_to account_path, status: :see_other
  end
end
