# Emails an invitation. Sending mail to an address someone typed is limited twice: by the admin who sends, so a stolen session
# cannot send without end, and by the address, so nobody is written to again and again. Both count posts, not records, so
# deleting a record gives nothing back.
module Admin
  class InvitationEmailsController < BaseController
    rate_limit to: 20, within: 1.hour, scope: :admin_invitations, by: -> { Current.account.id }, with: -> { too_many_tries }, only: :create
    rate_limit to: 3, within: 24.hours, name: "address", only: :create,
               by: -> { Token.digest(Account.normalize_email(params[:email])) },
               if: -> { SignInSettings.mail_on? && Account.email_shaped?(params[:email]) },
               with: -> { form_again(:too_many_requests, "That address has had 3 invitations in the last day. Make a link instead.") }

    def create
      return form_again(:unprocessable_content) unless SignInSettings.mail_on? # the page itself says the server sends no email
      return form_again(:unprocessable_content, "Enter an email address.") unless Account.email_shaped?(params[:email])

      invitation, token = Invitation.make!(sent_by: Current.account, email: params[:email])
      return stranger! unless invitation # unmade an admin since the request began

      return redirect_to(admin_invitations_path, status: :see_other, flash: banner("Invitation sent to #{invitation.email}.")) if InvitationDelivery.call(invitation, token)

      invitation.withdraw! # it may have reached the server, so its link must not stay live
      form_again(:unprocessable_content, "That email couldn't be sent. Try again, or make a link.")
    end

    private

    # The invite page again, with the typed address back in its field (cut, so a huge post is not echoed).
    def form_again(status, error = nil)
      @error = error
      @email = params[:email].first(Account::EMAIL_LIMIT) if params[:email].is_a?(String)
      render "admin/invitations/new", status: status
    end
  end
end
