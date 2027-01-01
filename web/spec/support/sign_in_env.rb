# The settings the sign-in feature, the native app setting and the operator's policy links read from the environment. A developer's
# exported shell must never change mail mode, the passkey origin, the app an instance names or what the footer links, so every
# example starts with all of them unset.
module SignInEnv
  VARIABLES = %w[
    TRUCEBEARER_SMTP_ADDRESS TRUCEBEARER_MAIL_FROM TRUCEBEARER_SMTP_PORT TRUCEBEARER_SMTP_USERNAME
    TRUCEBEARER_SMTP_PASSWORD TRUCEBEARER_PASSKEY_ORIGIN TRUCEBEARER_HOST TRUCEBEARER_IOS_APP_ID TRUCEBEARER_INVITE_ONLY
    TRUCEBEARER_PRIVACY_URL TRUCEBEARER_TERMS_URL
  ].freeze

  # Runs the block with exactly these variables set and the others of VARIABLES unset, then puts the real values back.
  def with_env(vars = {})
    saved = VARIABLES.to_h { |name| [ name, ENV[name] ] }
    VARIABLES.each { |name| ENV.delete(name) }
    vars.each { |name, value| ENV[name.to_s] = value.to_s }
    yield
  ensure
    saved.each { |name, value| value.nil? ? ENV.delete(name) : ENV[name] = value }
  end

  # Mail fully on: the server, the From address and the host the emailed link is built from.
  def with_mail_on(host: "play.example.org", &block)
    with_env({ "TRUCEBEARER_SMTP_ADDRESS" => "smtp.example.org", "TRUCEBEARER_MAIL_FROM" => "play@example.org", "TRUCEBEARER_HOST" => host }, &block)
  end
end

RSpec.configure do |config|
  config.include SignInEnv
  config.around do |example|
    with_env { example.run }
  end
end
