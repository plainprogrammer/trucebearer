# Asking for the code that deletes the signed-in account, and the page it is typed on. The choices travel with the person
# from page to page, and the server stores none of them.
class AccountDeletionCodesController < ApplicationController
  include AccountDeletionPages

  rate_limit to: 10, within: 3.minutes, scope: :account_deletion_code_client, by: -> { client_key }, with: -> { too_many_tries }, only: :create
  rate_limit to: 5, within: 15.minutes, scope: :account_deletion_code_account, by: -> { Current.account.id }, with: -> { too_many_tries }, only: :create

  # Only for a code that can still work, so that arriving here never says one was sent when none was.
  def show
    @chosen = chosen
    return if DeletionCode.live?(Current.account) && !only_admin? && !AccountDeletion.choice_problem(Current.account, @chosen)

    redirect_to account_delete_path, status: :see_other
  end

  def create
    return draw_confirmation if only_admin?

    choices = chosen
    problem = AccountDeletion.choice_problem(Current.account, choices)
    return draw_confirmation(problem: problem == :choose ? CHOOSE : CHANGED, choices: choices) if problem
    return too_many_tries if DeletionCode.over_daily_cap?(Current.account) || DeletionCode.spent?(Current.account)

    DeletionCodeDelivery.call(Current.account)
    redirect_to account_delete_code_path(choice: choices.presence), status: :see_other
  end
end
