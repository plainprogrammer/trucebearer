# The sign-in settings are checked once, at boot (spec 042 D11, D12). lib/ is autoloaded only after the initializers have run,
# so the file is required here, the way production.rb requires lib/cable_origins.
require_relative "../../lib/sign_in_settings"

# A malformed passkey origin stops the app with a clear message rather than failing every sign-in later.
SignInSettings.parse_origin!(ENV[SignInSettings::PASSKEY_ORIGIN]) if SignInSettings.value(SignInSettings::PASSKEY_ORIGIN)

# A mail setting is given but mail is off: say so, so nobody believes mail is on while the link and code go to the log.
Rails.application.config.after_initialize do
  if SignInSettings.partly_configured?
    Rails.logger.warn("Sign-in mail is off: set #{SignInSettings.missing_mail_variables.join(', ')} too. Sign-in links and codes go to this log until then.")
  end
end
