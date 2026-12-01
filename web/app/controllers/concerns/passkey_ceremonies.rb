# The two passkey ceremonies' plumbing for a controller: which origin and relying-party id are checked (spec 042 D12), and where the
# challenge lives (D3). With Passkey it is the only code that names the WebAuthn gem.
module PasskeyCeremonies
  extend ActiveSupport::Concern

  NONCE_COOKIE = :passkey_nonce

  private

  def relying_party
    WebAuthn::RelyingParty.new(
      allowed_origins: [ SignInSettings.passkey_origin(request) ], id: SignInSettings.passkey_rp_id(request), name: "Trucebearer"
    )
  end

  # Keeps the challenge on the server and sends the options. The browser gets a nonce in an encrypted cookie.
  def start_ceremony(purpose, options, account: nil)
    nonce = PasskeyChallenge.issue!(purpose: purpose, account_id: account&.id, challenge: options.challenge)
    cookies.encrypted[NONCE_COOKIE] = {
      value: nonce, expires: PasskeyChallenge::LIFETIME.from_now, httponly: true, same_site: :lax,
      secure: !!(Rails.configuration.force_ssl || Rails.env.production?)
    }
    render json: options.as_json
  end

  # The challenge of this browser's ceremony, or nil. The cookie goes whatever happens, so a failed answer has spent it too.
  def finish_ceremony(purpose, account: nil)
    nonce = cookies.encrypted[NONCE_COOKIE]
    cookies.delete(NONCE_COOKIE)
    PasskeyChallenge.consume(nonce, purpose: purpose, account_id: account&.id)
  end

  # What the browser sent as the credential (its toJSON()), as a Hash, or nil for anything else.
  def credential_params
    credential = params[:credential]
    credential.respond_to?(:to_unsafe_h) ? credential.to_unsafe_h : nil
  end

  def refused = render(json: { error: "refused" }, status: :unprocessable_content)

  def too_many_json = render(json: { error: "too_many" }, status: :too_many_requests)
end
