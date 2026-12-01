# Signing out: the row and the cookie go (spec 042 D7). Harmless when nobody is signed in.
class SessionsController < ApplicationController
  before_action :no_store

  def destroy
    end_session
    redirect_to root_path, status: :see_other
  end
end
