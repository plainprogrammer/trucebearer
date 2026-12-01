# The one sentence for a game with no open phase (spec 046 D11). The winner and the count come from Game#victory; a game whose last phase
# was revealed by an older build has no winner to name, so the sentence only says the game is over.
module GameOverHelper
  def game_over_text(game)
    victory = game.victory
    return "The game is over." unless victory

    "Game over: #{power_name(victory.power)} won with #{victory.centers} supply centers."
  end
end
