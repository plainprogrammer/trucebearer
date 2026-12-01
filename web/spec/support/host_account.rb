# Helpers for specs of spec 043, where a game's host is an account.
module HostAccount
  Legacy = Struct.new(:game, :host_token, :seat_token)

  # The one account of the example that hosts its games: Game.start!(host: host_account, ...). The same account for the whole example.
  def host_account = (@host_account ||= make_account(email: "host@example.org"))

  # A game made the way the playtest made it: a host token digest and no host account (spec 043 D3). It is written by Game.start!
  # and then one update_columns, which satisfies the games_have_one_host_or_one_link check. Returns a Legacy, whose .game,
  # .host_token and .seat_token read as the result of Game.start! did before spec 043. Its starting host is a throwaway account.
  def legacy_game(power: "england")
    started = Game.start!(host: make_account(email: unique_email), power: power)
    token = Token.generate
    started.game.update_columns(host_account_id: nil, host_token_digest: Token.digest(token))
    Legacy.new(started.game, token, started.seat_token)
  end
end
