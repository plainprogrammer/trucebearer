# Accounts and cookie values for every kind of spec (spec 043): model, request and system specs all need an account to host a
# game, and a spec that crafts a cookie needs the text the app would have written.
module AccountFactory
  def make_account(email: "ann@example.org", **attributes) = Account.create!(email: email, **attributes)

  # An address no other account of the example has, for a spec that needs several accounts.
  def unique_email = "host-#{SecureRandom.hex(4)}@example.org"

  # The raw text of a signed cookie value, as the app would have written it (the integration session sends it as given).
  def signed_cookie_value(name, value)
    request = ActionDispatch::Request.new(Rails.application.env_config.dup)
    request.cookie_jar.signed[name] = value
    request.cookie_jar[name]
  end

  # The raw text of an encrypted cookie value, as the app would have written it, for specs that craft a cookie.
  def encrypted_cookie_value(name, value)
    request = ActionDispatch::Request.new(Rails.application.env_config.dup)
    request.cookie_jar.encrypted[name] = value
    request.cookie_jar[name]
  end

  # What an encrypted cookie of an integration session holds, read the way the app reads it (nil when it is absent or unreadable).
  def decrypted_cookie_value(session, name)
    raw = session.cookies[name]
    return nil unless raw

    request = ActionDispatch::Request.new(Rails.application.env_config.merge("HTTP_COOKIE" => "#{name}=#{Rack::Utils.escape(raw)}"))
    request.cookie_jar.encrypted[name]
  end
end

RSpec.configure { |config| config.include AccountFactory }
