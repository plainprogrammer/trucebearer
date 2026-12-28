# The page an invitation link opens, and the accept it posts. The link only offers host right: the signed-in account that
# presses the button gets it. Opening it writes nothing, because mail scanners and previewers open links before the person does.
class InvitationAcceptancesController < ApplicationController
  REFUSALS = {
    used: "This invitation has already been used.",
    expired: "This invitation has expired.",
    withdrawn: "This invitation was withdrawn.",
    unknown: "That invitation link didn't work."
  }.freeze

  # Declared before the rate limit, so a 429 carries both: the address holds a secret.
  before_action { response.set_header("Referrer-Policy", "no-referrer") }
  before_action :no_store
  rate_limit to: 20, within: 1.minute, by: -> { client_key }, with: -> { too_many_tries }

  def show = answer

  def create = answer(accept: true)

  private

  # One set of ordered checks for the page and the post, so they cannot disagree.
  def answer(accept: false)
    token = params[:token]
    invitation = Invitation.find_by_token(token)
    return refuse(:unknown) unless invitation

    state = invitation.state
    return redirect_to(root_path, status: :see_other) if state == :used && signed_in? && invitation.redeemed_by_id == Current.account.id
    return refuse(state) unless state == :pending
    return sign_in_prompt(token) unless signed_in?
    return already_able if Current.account.host_right?

    accept ? accept!(invitation) : render_offer(token)
  end

  def render_offer(token)
    @token = token
    render :show
  end

  def accept!(invitation)
    outcome = invitation.accept!(Current.account)
    return refuse(:unknown) if outcome == :unknown # deleted since the lookup, which the query cache would answer again
    return answer unless outcome == :accepted # lost a race: answered from what the row says now

    flash[:banner] = { "kind" => "info", "text" => "Your account can now create games." }
    redirect_to root_path, status: :see_other
  end

  # Signed out: remember the way back, in place of any earlier one, since this is the page the person just opened.
  def sign_in_prompt(token)
    store_return(invitation_path(token: token))
    return redirect_to(sign_in_path, status: :see_other) if request.post?

    render :sign_in
  end

  # An account that needs no invitation leaves it for someone who does.
  def already_able = render(:already, status: request.post? ? :unprocessable_content : :ok)

  def refuse(reason)
    @words = REFUSALS.fetch(reason)
    @used_by_someone_signed_out = reason == :used && !signed_in?
    render :refused, status: :unprocessable_content
  end
end
