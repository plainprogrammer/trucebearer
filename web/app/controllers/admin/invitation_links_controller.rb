# Makes an invitation the admin passes on themselves, and shows its link and QR code once. The token travels to that one page
# in the flash, so it is in no column and in no address until the person opens it.
module Admin
  class InvitationLinksController < BaseController
    rate_limit to: 20, within: 1.hour, scope: :admin_invitations, by: -> { Current.account.id }, with: -> { too_many_tries }, only: :create

    def show
      @token = flash[:invitation_token]
      return if @token

      redirect_to admin_invitations_path, status: :see_other, flash: banner("A link is shown only once. Withdraw that invitation and make a new one.")
    end

    def create
      invitation, token = Invitation.make!(sent_by: Current.account)
      return stranger! unless invitation # unmade an admin since the request began

      flash[:invitation_token] = token
      redirect_to admin_invitation_link_path, status: :see_other
    end
  end
end
