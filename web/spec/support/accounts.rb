# Helpers for specs that need an account or a signed-in browser (spec 042). A request spec signs in without the real flow by
# putting a valid account_session cookie, signed the way the app signs it, into an integration session.
module Accounts
  def make_account(email: "ann@example.org", **attributes) = Account.create!(email: email, **attributes)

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

  # Where a response from an integration session redirected to, as a path; nil when it did not redirect. (The redirect_to matcher
  # reads the example's own response, not a session's.)
  def redirect_path(session) = session.response.redirect? ? URI(session.response.location).path : nil

  # Returns [session, row, token]: an integration session holding a live session of the account.
  def sign_in_session(account, session: open_session)
    row, token = Session.start(account)
    session.cookies["account_session"] = signed_cookie_value("account_session", token)
    [ session, row, token ]
  end
end

RSpec.configure { |config| config.include Accounts, type: :request }
