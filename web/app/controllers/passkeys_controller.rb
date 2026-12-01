# Adding, listing and removing passkeys (spec 042 D3, D9). Signed-in only.
class PasskeysController < ApplicationController
  before_action :no_store
  before_action :require_account

  def new; end
end
