# The list of invitations, the page with the two ways to invite, and deleting a finished record.
module Admin
  class InvitationsController < BaseController
    before_action :find_invitation, only: %i[delete destroy]

    def index
      Invitation.delete_finished # so an instance that runs no job queue sheds old records when an admin looks
      @invitations = Invitation.includes(:sent_by, :redeemed_by).order(created_at: :desc, id: :desc).to_a
    end

    def new; end

    def delete
      withdraw_first unless @invitation.finished_at
    end

    def destroy
      return withdraw_first unless @invitation.delete_finished!

      redirect_to admin_invitations_path, status: :see_other
    end

    private

    def withdraw_first = redirect_to(admin_invitations_path, status: :see_other, flash: banner("Withdraw it before deleting it."))
  end
end
