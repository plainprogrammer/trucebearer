# Deletes an account and keeps every game (docs/behavior/access.md, "Deleting an account").
#
# Everything is one write: the guards are read inside it, past the query cache, so nothing an earlier page showed is trusted.
# The phones are told only after it commits.
class AccountDeletion
  # The choice that retires a running game instead of handing it on.
  RETIRE = "retire".freeze

  # How long the reload messages get to reach the phones before the account's connections are closed: a close that overtakes
  # one would leave that phone showing the old page. Several times Solid Cable's polling interval (config/cable.yml). It is
  # only for those pages: what the account may do ends at the commit, whatever a page still shows.
  SETTLE = 0.5

  # A deletion that is refused. reason is :only_admin or :choices.
  class Refused < StandardError
    attr_reader :reason

    def initialize(reason)
      @reason = reason
      super(reason.to_s)
    end
  end

  # Copies the write-ahead log into the database and truncates it. Until then the log holds the pages as they were before a
  # deletion, and backups copy it. It runs after the commit and never fails or undoes anything: with a reader in the way it
  # waits the connection's busy timeout, then says so in the log. Nothing retries it: SQLite's automatic checkpoints copy the
  # log without truncating it, so the old pages stay until they are overwritten or the next deletion or wipe.
  #
  # @return [Boolean] whether the log is empty
  def self.empty_write_ahead_log
    busy = ActiveRecord::Base.uncached { ActiveRecord::Base.connection.select_value("PRAGMA wal_checkpoint(TRUNCATE)") }
    return true if busy.to_i.zero?

    Rails.logger.warn("the write-ahead log was not emptied: the database was busy. Run bin/rails accounts:wipe")
    false
  rescue StandardError => error
    Rails.logger.warn("the write-ahead log was not emptied: #{error.class}. Run bin/rails accounts:wipe")
    false
  end

  # Removes or clears what holds an address that has no account: invitations sent to it and sign-in links for it.
  #
  # @param email [String] the normalized address
  # @return [Integer] how many records held it
  def self.forget_address!(email)
    count = Account.transaction(requires_new: true) { Invitation.forget!(email: email) + SignInLink.where(email: email).delete_all }
    empty_write_ahead_log
    count
  end

  # Deletes the account, or refuses and changes nothing. Call it outside any transaction: what follows the commit (the reload
  # messages, emptying the log, the wait) would otherwise run before it, under the write lock.
  #
  # @param account [Account] the account to delete
  # @param choices [Hash{String => String}] for each running hosted game's public id, a candidate's power or RETIRE; a choice
  #   for any other game is ignored
  # @param settle [Numeric] seconds between the reload messages and closing the account's connections, after the commit and so
  #   outside every lock; 0 for a caller that shouldn't wait
  # @return [void]
  # @raise [Refused] :only_admin for the instance's only admin, :choices when a running game has no choice that stands
  # @raise [Account::Gone] when the account is already deleted
  def self.run!(account, choices: {}, settle: SETTLE) = new(account, choices, settle).run!

  # The games the account hosts that are still going (not retired, with an unrevealed phase), each of which needs a choice.
  #
  # @param account_id [Integer]
  # @return [Array<Game>] oldest first, with their seats
  def self.running_games(account_id)
    Game.listed.where(host_account_id: account_id, id: Phase.where(revealed_at: nil).select(:game_id)).includes(:seats).order(:id).to_a
  end

  # The seats of a game that may take it over: claimed by an account other than the host's.
  #
  # @param game [Game]
  # @param account_id [Integer] the host who goes
  # @return [Array<Seat>] in the gem's order of powers
  def self.candidates(game, account_id)
    order = RulesEngine.powers.map { |power| power.id.to_s }
    game.seats.to_a.select { |seat| seat.account_id && seat.account_id != account_id }.sort_by { |seat| order.index(seat.power) }
  end

  # Whether the account is the instance's only admin, who can't be deleted.
  #
  # @param account [Account]
  # @return [Boolean]
  def self.only_admin?(account) = account.admin? && !Account.uncached { Account.where(admin: true).where.not(id: account.id).exists? }

  # What stands in the way of deleting with these choices, as the pages ask before sending or spending a code. The deletion
  # reads it all again under its lock.
  #
  # @param account [Account]
  # @param choices [Hash{String => String}] as run! takes them
  # @return [Symbol, nil] :choose when a running game has no choice, :changed when a chosen power can't take its game over
  def self.choice_problem(account, choices)
    games = running_games(account.id)
    return :choose if games.any? { |game| choices[game.public_id].blank? }

    :changed unless games.all? { |game| choices[game.public_id] == RETIRE || candidates(game, account.id).any? { |seat| seat.power == choices[game.public_id] } }
  end

  # How many games the account hosts that are over, retired ones included. They stay with no host.
  #
  # @param account [Account]
  # @return [Integer]
  def self.over_count(account) = Game.where(host_account_id: account.id).count - running_games(account.id).size

  # Sends what is still waiting to go to the cable, for a short process such as a rake task: the production adapter writes from a
  # thread of its own, which the process would not wait for. A web server never calls it, since it closes the cable.
  #
  # @return [void]
  def self.flush_live_updates! = ActionCable.server.pubsub.shutdown

  def initialize(account, choices, settle)
    @account_id = account.id
    @choices = choices.to_h
    @settle = settle
  end

  # See AccountDeletion.run!.
  #
  # @return [void]
  def run!
    hosted = Account.transaction(requires_new: true) { Account.uncached { delete! } }
    hosted.each(&:announce_host_change)
    self.class.empty_write_ahead_log
    sleep(@settle) if hosted.any? && @settle.positive?
    close_connections
    nil
  end

  private

  # Under the write lock. Returns the hosted games whose pages change.
  def delete!
    account = Account.find_by(id: @account_id) or raise Account::Gone
    refuse_the_only_admin(account)
    settled = self.class.running_games(account.id).map { |game| [ game, chosen_seat(game) ] } # every choice checked before any write
    hosted = Game.listed.where(host_account_id: account.id).to_a

    settled.each { |game, seat| seat ? game.hand_to!(seat) : game.write_retirement! }
    Game.release_hosted!(account.id)
    remove_records_of(account)
    account.destroy! # passkeys and sessions go with it, and the claims on its seats are cleared
    hosted
  end

  def refuse_the_only_admin(account)
    return unless account.admin?

    others = Account.where(admin: true).where.not(id: account.id)
    raise Refused.new(:only_admin) unless others.exists?
  end

  # The seat a running game is handed to, or nil to retire it.
  def chosen_seat(game)
    choice = @choices[game.public_id]
    return nil if choice == RETIRE

    self.class.candidates(game, @account_id).find { |seat| seat.power == choice } or raise Refused.new(:choices)
  end

  def remove_records_of(account)
    Invitation.forget!(account_id: account.id, email: account.email)
    SignInLink.where(email: account.email).delete_all
    PasskeyChallenge.where(account_id: account.id).delete_all
    DeletionCode.where(account_id: account.id).delete_all
  end

  # The account's open sockets, which were admitted as this account. A reconnect has no session and is admitted to no host
  # stream. A cable failure never undoes a deletion that has committed.
  def close_connections
    ActionCable.server.remote_connections.where(account_id: @account_id).disconnect
  rescue StandardError => error
    Rails.logger.warn("cable disconnect failed: #{error.class}")
  end
end
