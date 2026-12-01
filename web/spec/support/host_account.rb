# Helpers for specs of spec 043, where a game's host is an account.
module HostAccount
  # The one account of the example that hosts its games: Game.start!(host: host_account, ...). The same account for the whole example.
  def host_account = (@host_account ||= make_account(email: "host@example.org"))

  # A game written the pre-043 way: a host token digest and no host account. Returns the game's Started, which has .game,
  # .host_token and .seat_token. A later phase replaces the body and keeps those three readers.
  def legacy_game(power: "england") = Game.start!(power: power)
end
