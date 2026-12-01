# The "Check your email" page (spec 042 D5, D10). Only the browser that asked has the cookie that opens it.
class SignInChecksController < ApplicationController
  include SignInPending

  before_action :no_store

  def show
    @row = pending_rows.live.last
    redirect_to sign_in_path, status: :see_other unless @row
  end
end
