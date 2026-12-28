# The results stream's channel. It streams from the game's results stream (results:<public id>) and sends a page that is behind the reveal's
# own content-free refresh, so a phone that slept through a change is redrawn when it reconnects. A page's signed name says what it was drawn
# as, in one of two shapes. A page of an open game carries results:<public id>:<number>, the number of the open phase it was drawn for: it is
# behind when that phase has been revealed by now, or when the number is above the game's latest phase (a reopening removed it). A page of a
# game that is over carries results:<public id>:over:<stamp>, the stamp of the phase that ended it (Phase#reveal_stamp): it is behind unless
# the game's latest phase still has that stamp, which an open phase has none of. In a retired game a page of either shape is behind, since a
# retired game's pages name no stream. The message is Game#refresh_message; this class renders
# nothing and reads the game, one phase's revealed time and the game's latest phase only.
class ResultsChannel < Turbo::StreamsChannel
  NAME = /\Aresults:(?<id>#{Game::PUBLIC_ID_PATTERN}):(?:(?<number>[1-9]\d*)|over:(?<stamp>[1-9]\d*))\z/

  def subscribed
    name = verified_stream_name_from_params
    match = name.is_a?(String) && NAME.match(name)
    game = match && Game.find_by(public_id: match[:id])
    return reject unless game

    behind = game.retired? || (match[:stamp] ? game.phases.last.reveal_stamp != match[:stamp] : phase_behind?(game, match[:number].to_i))
    return reject if behind.nil?

    stream_from "results:#{game.public_id}"
    transmit game.refresh_message if behind
  end

  private

  # Whether a page drawn for phase `number` is behind, or nil for a name to reject: a number the game has no phase for and that is not above
  # its latest.
  def phase_behind?(game, number)
    phase = game.phases.find_by(number: number)
    return !phase.revealed_at.nil? if phase

    number > game.phases.maximum(:number) || nil # the latest is asked only when the phase is gone
  end
end
