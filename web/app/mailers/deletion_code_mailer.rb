# The mail with the code that deletes an account. It carries no link: a code can be typed only by someone already signed in.
class DeletionCodeMailer < ApplicationMailer
  def code(email, code)
    @code = code
    mail to: email, subject: "Your code to delete your Trucebearer account"
  end
end
