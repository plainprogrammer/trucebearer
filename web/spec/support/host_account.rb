# Helpers for specs of spec 043, where a game's host is an account. In phase 1 of the plan only the legacy game is here.
module HostAccount
  # A game written the pre-043 way: a host token digest and no host account. Returns the game's Started, which has .game,
  # .host_token and .seat_token. A later phase replaces the body and keeps those three readers.
  def legacy_game(power: "england") = Game.start!(power: power)
end
