# Everything under /admin. An admin is an account marked by the admins:add rake task. Anyone else gets the stranger response,
# the answer for a page that does not exist, before anything the app decides or counts for itself
# (docs/behavior/secrecy.md, "The stranger response"). Only Rails' own forgery check runs earlier, for everyone alike.
module Admin
  class BaseController < ApplicationController
    before_action :require_admin
    before_action :no_store

    private

    def require_admin
      stranger! unless Current.account&.admin?
    end

    def banner(text)
      { banner: { "kind" => "info", "text" => text } }
    end

    # The record a path names, or the stranger response. An id is digits with no leading zero.
    def record_named(model)
      id = params[:id].to_s
      record = model.find_by(id: id) if id.match?(/\A[1-9][0-9]{0,17}\z/)
      stranger! unless record
      record
    end

    def find_invitation = (@invitation = record_named(Invitation))
  end
end
