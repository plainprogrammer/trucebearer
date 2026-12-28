# The invitation email: the link and how long it lasts. It names no inviter, so no admin's address goes out with it.
class InvitationMailer < ApplicationMailer
  def invite(email, url)
    @url = url
    @host = SignInSettings.value("TRUCEBEARER_HOST")
    @days = Invitation::LIFETIME.in_days.to_i
    mail to: email, subject: "Your invitation to host on Trucebearer"
  end
end
