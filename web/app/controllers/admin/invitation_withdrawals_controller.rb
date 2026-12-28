# Withdraws an unused invitation, after a confirmation. Any admin may.
module Admin
  class InvitationWithdrawalsController < BaseController
    before_action :find_invitation

    def show
      no_longer_pending unless @invitation.state == :pending
    end

    def create
      return no_longer_pending unless @invitation.withdraw!

      redirect_to admin_invitations_path, status: :see_other
    end

    private

    def no_longer_pending = redirect_to(admin_invitations_path, status: :see_other, flash: banner("That invitation is no longer pending."))
  end
end
