# The words of the reopening's confirmation (spec 047 D4): what the phase that will be removed holds, as a sentence. A total over all seats; it
# never names an order, a province or a seat.
module ReopeningsHelper
  def reopen_count_sentence(preview)
    parts = [ [ preview.orders, "saved order" ], [ preview.step_ins, "step-in" ], [ preview.reissued, "reissue" ], [ preview.board_changes, "board change" ] ]
            .select { |count, _| count.positive? }.map { |count, word| "#{count} #{word}#{'s' unless count == 1}" }
    return "Nothing has been saved in it, so nothing is lost." if parts.empty?

    "It holds #{parts.to_sentence(last_word_connector: ' and ', two_words_connector: ' and ')}."
  end
end
