# The operator's side of deleting an account (docs/behavior/access.md, "Deleting an account"). Every line it prints holds
# game ids, powers and counts only: an address is read and never written out.
namespace :accounts do
  usage = "Give an address: bin/rails accounts:delete EMAIL=<address> [HAND=<game id>:<power>,...] [RETIRE=1]"
  hand_shape = "HAND must be <game id>:<power>, separated by commas, with each game once."
  changed = "Something changed while this ran. Nothing was deleted. Run it again."
  # Asked again after a deletion: when the log can't be emptied the operator is the only one who can finish the job.
  wipe_wanted = lambda do
    next if AccountDeletion.empty_write_ahead_log

    puts "The database was busy, so its files may still hold the address. Run bin/rails accounts:wipe in a moment."
  end

  # { public id => power } from HAND, or nil when it is not that shape.
  read_hand = lambda do |text|
    powers = RulesEngine.powers.map { |power| power.id.to_s }
    pairs = text.to_s.split(",", -1).map { |item| item.strip.split(":", -1) }
    next unless pairs.all? { |pair| pair.size == 2 && pair[0].match?(/\A[A-Za-z0-9]{12}\z/) && powers.include?(pair[1]) }

    pairs.to_h if pairs.map(&:first).uniq.size == pairs.size
  end

  # The running games and who can take each over, as the refusal lists them.
  choices_wanted = lambda do |account|
    lines = AccountDeletion.running_games(account.id).map do |game|
      powers = AccountDeletion.candidates(game, account.id).map(&:power)
      "#{game.public_id}: #{powers.any? ? powers.join(', ') : 'nobody, so retire it'}"
    end
    [ "Choose what happens to each running game. Hand it on with HAND=<game id>:<power>, or add RETIRE=1 to retire every game HAND does not name.", *lines ].join("\n")
  end

  desc "Delete an account and keep every game: bin/rails accounts:delete EMAIL=<address> [HAND=<game id>:<power>,...] [RETIRE=1]"
  task delete: :environment do
    abort usage unless Account.email_shaped?(ENV["EMAIL"])

    email = Account.normalize_email(ENV["EMAIL"])
    hand = read_hand.call(ENV["HAND"]) or abort hand_shape
    abort "To retire every game HAND does not name, give RETIRE=1." unless [ nil, "", "1" ].include?(ENV["RETIRE"])

    account = Account.find_by(email: email)
    unless account
      removed = AccountDeletion.forget_address!(email)
      puts "No account with that address. Removed or cleared #{removed} #{'record'.pluralize(removed)} that held it."
      wipe_wanted.call
      next
    end

    running = AccountDeletion.running_games(account.id).index_by(&:public_id)
    hand.each do |id, power|
      game = running[id] or abort "#{id} is not a running game this account hosts. Nothing was deleted."
      abort "#{power} can't take #{id} over. Nothing was deleted." unless AccountDeletion.candidates(game, account.id).any? { |seat| seat.power == power }
    end

    retired = ENV["RETIRE"] == "1" ? running.keys - hand.keys : []
    begin
      # No wait: a task has no request to hold open, and a phone of the person's own that misses the reload is refused anyway.
      AccountDeletion.run!(account, choices: hand.merge(retired.index_with(AccountDeletion::RETIRE)), settle: 0)
    rescue AccountDeletion::Refused => refused
      abort "That account is the only admin. Add another first: bin/rails admins:add EMAIL=<address>" if refused.reason == :only_admin

      abort choices_wanted.call(account)
    rescue Account::Gone
      abort changed
    end

    AccountDeletion.flush_live_updates!
    hand.each { |id, power| puts "#{id}: handed to #{power}" }
    retired.each { |id| puts "#{id}: retired" }
    puts "The account is deleted."
    wipe_wanted.call
  end

  desc "Rewrite the database file so it holds no deleted rows: bin/rails accounts:wipe"
  task wipe: :environment do
    ActiveRecord::Base.connection.execute("VACUUM")
    abort "The database is busy. Run it again in a moment." unless AccountDeletion.empty_write_ahead_log

    puts "The database file was rewritten."
  rescue ActiveRecord::StatementInvalid => error # VACUUM takes no values, so the reason holds no address
    abort "The database file was not rewritten: #{error.message}. If it is busy, run this again in a moment; it needs free disk space of up to twice the database's size."
  end
end
