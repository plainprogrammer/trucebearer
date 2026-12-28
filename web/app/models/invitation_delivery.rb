# Sends an emailed invitation, in the request and never through a job: the token exists only now, and queue arguments are
# logged. The link is built from TRUCEBEARER_HOST, never from the request. The caller has checked that mail is on.
class InvitationDelivery
  # True when the mail server took it. A failure is one error line naming only its class.
  def self.call(invitation, token)
    InvitationMailer.invite(invitation.email, "#{SignInSettings.mail_link_base}/invitation?token=#{token}").deliver_now
    true
  rescue StandardError => error
    Rails.logger.error("Invitation mail delivery failed: #{error.class}")
    false
  end
end
