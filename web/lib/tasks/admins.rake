# bin/rails admins:add EMAIL=<address> and admins:remove EMAIL=<address>: the only ways to make or unmake an admin, who invites
# hosts. No page grants it, so reaching the server is the proof (docs/architecture.md, "Accounts and sign-in").
namespace :admins do
  account_named = lambda do
    Account.find_by(email: Account.normalize_email(ENV["EMAIL"])) ||
      abort("No account with that address. Ask the person to sign in once first.")
  end

  desc "Make an account an admin: bin/rails admins:add EMAIL=<address>"
  task add: :environment do
    account = account_named.call
    puts account.make_admin! ? "#{account.email} is now an admin." : "#{account.email} is already an admin."
  end

  desc "Unmake an admin and withdraw their unused invitations: bin/rails admins:remove EMAIL=<address>"
  task remove: :environment do
    account = account_named.call
    withdrawn = account.remove_admin!
    next puts "#{account.email} is not an admin." unless withdrawn

    puts "#{account.email} is no longer an admin. #{withdrawn} pending #{'invitation'.pluralize(withdrawn)} withdrawn."
  end
end
