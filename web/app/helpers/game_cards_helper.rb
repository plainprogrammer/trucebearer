# The date a game started, as the table reads it (StepInsHelper#table_date).
module GameCardsHelper
  def game_started(game) = table_date(game.created_at)
end
