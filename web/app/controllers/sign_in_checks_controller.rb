# The "Check your email" page. Only the browser that asked has the cookie that opens it.
class SignInChecksController < ApplicationController
  include SignInPending

  before_action :no_store

  def show
    @row = pending_rows.live.last
    redirect_to sign_in_path, status: :see_other unless @row
  end
end
