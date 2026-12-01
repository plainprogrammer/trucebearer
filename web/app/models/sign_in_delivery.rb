# The one place that decides whether a sign-in link goes by mail or into the log (spec 042 D11). Delivery is made in the request, never
# through a job: the token and code exist only now, and queue arguments are logged. A failing mail server is one error line and the
# same answer for the person (D10); the row stays and simply expires.
class SignInDelivery
  # Returns the new row. The token is escaped in the link: it is base64 and can hold + / and =.
  def self.call(email, request:)
    row, token, code = SignInLink.issue!(email)
    path = "/sign-in/link?token=#{ERB::Util.url_encode(token)}"
    begin
      if SignInSettings.mail_on?
        SignInMailer.link(row.email, "#{SignInSettings.mail_link_base}#{path}", code).deliver_now
      else
        Rails.logger.info("Sign-in link for #{email}: #{request.base_url}#{path} code: #{code}")
      end
    rescue StandardError => error
      Rails.logger.error("Sign-in mail delivery failed: #{error.class}")
    end
    row
  end
end
