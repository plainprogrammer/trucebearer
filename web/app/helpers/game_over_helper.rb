# The one sentence for a game with no open phase (spec 046 D11, spec 050 D7). A game the table ended by a draw says so. Otherwise the winner and the
# count come from Game#victory; a game whose last phase was revealed by an older build has no winner to name, so the sentence only says the game is over.
module GameOverHelper
  def game_over_text(game)
    return "Game over: the table agreed a draw." if game.draw

    victory = game.victory
    return "The game is over." unless victory

    "Game over: #{power_name(victory.power)} won with #{victory.centers} supply centers."
  end
end
