# The sign-in page (spec 042 D2, D8). A signed-in browser has nothing to do here and goes to its account.
class SignInsController < ApplicationController
  before_action :no_store

  def show
    redirect_to account_path, status: :see_other if signed_in?
  end
end
