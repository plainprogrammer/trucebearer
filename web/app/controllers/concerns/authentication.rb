# The account session of a request: the cookie, the row behind it, and the three things a controller does with it.
# It never touches the guest cookies (host_, seat_, step_in_). Two game access checks read it: host? and `seat_of`, a seat's
# second way in; no stranger response does. The cable connection is the one other reader (ApplicationCable::Connection), to
# identify the account of a socket for the host-flag stream, and it writes nothing.
module Authentication
  extend ActiveSupport::Concern

  COOKIE = :account_session

  included do
    before_action :resume_session
    rescue_from(ActiveRecord::InvalidForeignKey, Account::Gone) { |error| signed_out_if_gone(error) }
    helper_method :signed_in?, :passkeys_offered?
  end

  private

  def signed_in? = Current.account.present?

  # An account deleted while its request ran: the database refused a write made for it, or the write found it gone. The browser
  # is answered as any signed-out one (docs/behavior/access.md, "Deleting an account"). Any other such error stays one.
  def signed_out_if_gone(error)
    raise error unless Current.account && !Account.uncached { Account.exists?(Current.account.id) }

    end_session
    require_account
  end

  # A browser is always offered passkeys. A native shell is offered them only on an instance that names an app for its platform,
  # because a web view hands passkeys only to an app its site is associated with (docs/behavior/native-shells.md, "Passkeys in a shell").
  def passkeys_offered? = !hotwire_native_app? || NativeAssociation.passkeys_offered_to_shell?(request.user_agent)

  # A forged, unsigned, tampered, old or unknown cookie is signed out and deleted, never an error. No cookie, no query.
  def resume_session
    return if cookies[COOKIE].nil?

    row = Session.find_live(cookies.signed[COOKIE])
    return cookies.delete(COOKIE) unless row

    row.touch_if_stale!
    Current.session = row
    Current.account = row.account
  end

  # A new Rails session (so a new CSRF token) and a new account session at every sign-in. Signing in while signed in
  # replaces the old row.
  def start_session_for(account)
    Current.session&.destroy
    reset_session
    forget_sign_in_state
    row, token = Session.start(account)
    cookies.signed.permanent[COOKIE] = { value: token, httponly: true, same_site: :lax, secure: !!(Rails.configuration.force_ssl || Rails.env.production?) }
    Current.session = row
    Current.account = account
  end

  def end_session
    Current.session&.destroy
    reset_session
    forget_sign_in_state
    cookies.delete(SignInReturn::RETURN_COOKIE)
    cookies.delete(COOKIE)
    Current.reset
  end

  # The pending-link and passkey-challenge cookies belong to a sign-in in progress. Whoever uses the browser next must not find them.
  def forget_sign_in_state
    cookies.delete(:sign_in_pending)
    cookies.delete(:passkey_nonce)
  end

  # Where a successful sign-in lands: the stored return path once (docs/behavior/access.md, "Accounts and signing in"), for an account made
  # just now "Add a passkey" where passkeys are offered, otherwise the home page.
  def landing_path(account_made) = take_return || (account_made && passkeys_offered? ? new_account_passkey_path : root_path)

  # A page sends a signed-out browser to sign in, with no return address (so no open redirect) unless the page stored its own fixed one first
  # with remember_return; a JSON route says so in JSON.
  def require_account
    return if signed_in?
    return render(json: { error: "signed_out" }, status: :unauthorized) if request.format.json?

    redirect_to sign_in_path, status: :see_other
  end

  # The before_action of a page a signed-out person came to on purpose: stores the page's own fixed path (never one read from the request)
  # so signing in comes back to it (docs/behavior/access.md, "Accounts and signing in"). Run it before require_account, which redirects. A
  # JSON request gets its 401 and no cookie, and a path an earlier page stored stays: a claim page promised the person a way back.
  def remember_return(path) = (store_return(path) unless signed_in? || request.format.json? || return_stored?)
end
