class ApplicationMailer < ActionMailer::Base
  default from: -> { SignInSettings.value("TRUCEBEARER_MAIL_FROM") || "Trucebearer <noreply@localhost>" }
  layout "mailer"
end
