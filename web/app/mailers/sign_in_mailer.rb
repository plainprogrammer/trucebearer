# The sign-in email: the link, the code, how long they last.
class SignInMailer < ApplicationMailer
  def link(email, url, code)
    @url = url
    @code = code
    mail to: email, subject: "Your Trucebearer sign-in link"
  end
end
