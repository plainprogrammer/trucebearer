# What the two controllers of deleting an account share (docs/behavior/access.md, "Deleting an account"): the choices as they
# arrive, and the confirmation page, which either of them draws again when something stands in the way.
module AccountDeletionPages
  extend ActiveSupport::Concern

  CHOOSE = "Choose what happens to each game.".freeze
  CHANGED = "Something changed. Check your choices.".freeze

  included do
    before_action :no_store
    before_action :require_account # before the rate limits of either controller, which read the account
  end

  private

  # The choices for the account's running games, each a power or "retire". Anything else posted is dropped, so nothing of it
  # reaches the next page's address.
  def chosen
    given = params[:choice]
    return {} unless given.is_a?(ActionController::Parameters)

    allowed = RulesEngine.powers.map { |power| power.id.to_s } << AccountDeletion::RETIRE
    AccountDeletion.running_games(Current.account.id).each_with_object({}) do |game, kept|
      kept[game.public_id] = given[game.public_id] if allowed.include?(given[game.public_id])
    end
  end

  def only_admin? = AccountDeletion.only_admin?(Current.account)

  # The confirmation, as it stands now. With a problem it is the answer to a request that changed nothing.
  def draw_confirmation(problem: nil, choices: {})
    @problem = problem
    @chosen = choices
    @only_admin = only_admin?
    load_confirmation unless @only_admin
    status = problem || (@only_admin && request.post?) ? :unprocessable_content : :ok
    render "account_deletions/show", status: status
  end

  def load_confirmation
    account = Current.account
    @seats = account.claimed_seats.includes(:game).sort_by { |seat| [ -seat.game.created_at.to_f, -seat.game_id ] }
    @games = AccountDeletion.running_games(account.id).map { |game| [ game, AccountDeletion.candidates(game, account.id) ] }
    @over = AccountDeletion.over_count(account)
  end
end
