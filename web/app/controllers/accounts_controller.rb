# The account page: the email, the name, the passkeys, sign-out. Signed-in only.
class AccountsController < ApplicationController
  before_action :no_store
  before_action(only: :show) { remember_return(account_path) } # before require_account, which redirects
  before_action :require_account

  def show
    load_page
  end

  # Sets, changes or clears the name of the signed-in account, and nothing else: the account is the session's, whatever is posted.
  def update
    name = CleanName.call(params[:name])
    return name_too_long(name) if name && name.length > CleanName::LIMIT

    Current.account.update!(name: name)
    redirect_to account_path, status: :see_other
  end

  RETIRED_LIMIT = 40 # as many as the home page reads of the account's games

  private

  def load_page
    @passkeys = Current.account.passkeys.order(:created_at, :id)
    @name = Current.account.name
    # The seats this account claimed, newest game first, as the home page orders games: two queries, whatever the count.
    @claimed = Current.account.claimed_seats.includes(:game).sort_by { |seat| [ -seat.game.created_at.to_f, -seat.game_id ] }
    # The games this account hosts and has retired, which the home page no longer lists: one query.
    @retired = Current.account.hosted_games.retired.order(retired_at: :desc, id: :desc).limit(RETIRED_LIMIT).to_a
  end

  def name_too_long(name)
    load_page
    @name = name.first(CleanName::LIMIT) # the host's own text back, cut so a huge post is not echoed
    @name_error = "Keep the name to #{CleanName::LIMIT} characters or fewer."
    render :show, status: :unprocessable_content
  end
end
