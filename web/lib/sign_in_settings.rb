require "uri"

# What the sign-in feature reads from the environment (spec 042 D11, D12). Every method takes the environment as an argument, so a
# spec can give it any combination without touching ENV, and production.rb can read it before the app's autoloading starts.
module SignInSettings
  MAIL_VARIABLES = %w[ TRUCEBEARER_SMTP_ADDRESS TRUCEBEARER_MAIL_FROM TRUCEBEARER_HOST ].freeze
  PASSKEY_ORIGIN = "TRUCEBEARER_PASSKEY_ORIGIN".freeze

  def self.value(name, env = ENV) = env[name].to_s.strip.presence

  def self.missing_mail_variables(env = ENV) = MAIL_VARIABLES.reject { |name| value(name, env) }

  # Mail is on only when the server, the From address and the host the emailed link is built from are all set (D11).
  def self.mail_on?(env = ENV) = missing_mail_variables(env).empty?

  # A mail setting is given but mail is still off, so the operator must be told at boot. TRUCEBEARER_HOST alone is no sign: every deploy sets it.
  def self.partly_configured?(env = ENV) = !mail_on?(env) && %w[ TRUCEBEARER_SMTP_ADDRESS TRUCEBEARER_MAIL_FROM ].any? { |name| value(name, env) }

  def self.boot_warning(env = ENV)
    return unless partly_configured?(env)

    "Sign-in mail is off: set #{missing_mail_variables(env).join(', ')} too. Sign-in links and codes go to this log until then."
  end

  # The emailed link is never built from the request's Host header, which a stranger controls (D11).
  def self.mail_link_base(env = ENV) = "https://#{value('TRUCEBEARER_HOST', env)}"

  def self.smtp_settings(env = ENV)
    port = (value("TRUCEBEARER_SMTP_PORT", env) || 587).to_i
    settings = { address: value("TRUCEBEARER_SMTP_ADDRESS", env), port: port, open_timeout: 5, read_timeout: 5, openssl_verify_mode: "peer" }
    settings.merge!(port == 465 ? { tls: true } : { enable_starttls: :always })
    user = value("TRUCEBEARER_SMTP_USERNAME", env)
    settings.merge!(user_name: user, password: env["TRUCEBEARER_SMTP_PASSWORD"].to_s, authentication: :plain) if user
    settings
  end

  # An origin is a scheme, a host and perhaps a port: no path, no trailing slash, no query. Anything else stops the app (D12).
  def self.parse_origin!(raw)
    uri = begin
      URI.parse(raw.to_s)
    rescue URI::InvalidURIError
      nil
    end
    ok = uri.is_a?(URI::HTTP) && uri.host.present? && uri.path.empty? && uri.query.nil? && uri.fragment.nil? && !raw.to_s.end_with?("/")
    # The form a browser sends: lower-case host, no user info, no default port. Anything else would fail every ceremony quietly.
    ok &&= uri.userinfo.nil? && raw.to_s == "#{uri.scheme}://#{uri.host.downcase}#{uri.port == uri.default_port ? '' : ":#{uri.port}"}"
    raise ArgumentError, "#{PASSKEY_ORIGIN} must be an origin as a browser writes it, such as https://play.example.org (lower case, no default port, no path), not #{raw.inspect}" unless ok

    raw.to_s
  end

  # The one origin passkeys are made and checked for: the setting, else https and the host, else the request's own origin (D12).
  def self.passkey_origin(request, env = ENV)
    set = value(PASSKEY_ORIGIN, env)
    return parse_origin!(set) if set

    host = value("TRUCEBEARER_HOST", env)
    host ? "https://#{host}" : request.base_url
  end

  def self.passkey_rp_id(request, env = ENV) = URI.parse(passkey_origin(request, env)).host
end
