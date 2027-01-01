# bin/rails games:assign GAME=<public id> EMAIL=<address>: the maintainer sets a game's host account.
# It works for a playtest game nobody has claimed, one that already has a host and one a deleted account left without, and it
# retires the host link.
namespace :games do
  desc "Set a game's host: bin/rails games:assign GAME=<public id> EMAIL=<address>"
  task assign: :environment do
    game = Game.find_by(public_id: ENV["GAME"].to_s)
    account = Account.find_by(email: Account.normalize_email(ENV["EMAIL"]))
    abort "No game with that public id." unless game
    abort "No account with that address. Ask the person to sign in once first." unless account

    begin
      Game.assign_host!(game, account)
    rescue ActiveRecord::InvalidForeignKey # the account was deleted since the lookup
      abort "No account with that address. It was deleted just now."
    end
    puts "Game #{game.public_id} is now hosted by #{account.email}."
  end
end
