# The confirmation of deleting the signed-in account, and the deletion. The emailed code is the only proof: a signed-in
# session alone, a passkey included, never deletes (docs/behavior/access.md, "Deleting an account").
class AccountDeletionsController < ApplicationController
  include AccountDeletionPages

  GOODBYE = "Your account is deleted. If your phone saved a passkey for this server, you can remove it in the phone's settings.".freeze

  before_action(only: :show) { remember_return(account_delete_path) }
  rate_limit to: 10, within: 3.minutes, scope: :account_deletion_entry, by: -> { client_key }, with: -> { too_many_tries }, only: :create

  def show
    draw_confirmation
  end

  # The choices are checked before the code, so a right code is not lost to a stale page, and again under the deletion's lock.
  def create
    return draw_confirmation if only_admin?

    choices = chosen
    return draw_confirmation(problem: CHANGED, choices: choices) if AccountDeletion.choice_problem(Current.account, choices)
    return wrong_code(choices) unless DeletionCode.right?(Current.account, params[:deletion_code])

    delete_account(choices)
  end

  private

  def delete_account(choices)
    AccountDeletion.run!(Current.account, choices: choices)
    end_session
    flash[:banner] = { "kind" => "info", "text" => GOODBYE }
    redirect_to root_path, status: :see_other
  rescue AccountDeletion::Refused => refused
    draw_confirmation(problem: (CHANGED if refused.reason == :choices), choices: choices)
  end

  def wrong_code(choices)
    @chosen = choices
    @error = "That code didn't work."
    render "account_deletion_codes/show", status: :unprocessable_content
  end
end
