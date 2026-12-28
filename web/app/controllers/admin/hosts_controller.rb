# Who can host, how each got the right and their games; and taking it from an invited account that never used it.
module Admin
  class HostsController < BaseController
    before_action :find_account, only: %i[remove destroy]

    def index
      @accounts = Account.with_host_right.includes(:hosted_games).order(:email).to_a
      @phases = Phase.latest_by_game(@accounts.flat_map { |account| account.hosted_games.map(&:id) })
    end

    def remove
      keeps_right unless @account.removable_host_right?
    end

    def destroy
      return keeps_right unless Account.remove_host_right(@account.id) # one conditional write: they may have made a game since

      redirect_to admin_hosts_path, status: :see_other
    end

    private

    def find_account = (@account = record_named(Account))

    def keeps_right
      redirect_to admin_hosts_path, status: :see_other,
                  flash: banner("#{@account.email} keeps host right: only an invited account that has never hosted can lose it.")
    end
  end
end
