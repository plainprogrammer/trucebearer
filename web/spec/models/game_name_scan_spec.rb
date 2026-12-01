require "rails_helper"

# Spec 121 AC-3.6 and AC-4.8: the name reaches a page only through the escaping helpers, and a name line can't draw an order.
RSpec.describe "The source that draws a game's name" do
  FILES = %w[app/views/home/_game_card.html.erb app/views/hosts/_game_name.html.erb app/views/games/new.html.erb
             app/helpers/game_cards_helper.rb].freeze

  # The source without its comments (a word in a comment is no use of it).
  def code(path)
    File.read(Rails.root.join(path)).gsub(/<%#.*?%>/m, "").lines.reject { |line| line.strip.start_with?("#") }.join
  end

  it "uses none of the markup-trusting helpers on the name (AC-3.6)" do
    FILES.each do |path|
      expect(code(path)).not_to match(/\b(?:raw|html_safe|sanitize|simple_format|safe_join)\b|<%==/), "#{path} must draw the name as escaped text only"
    end
  end

  it "reads no order, count or submitted state in the files that draw it (AC-4.8)" do
    source = FILES.first(2).push("app/helpers/game_cards_helper.rb").map { |path| code(path) }.join("\n")

    %w[saved_orders SavedOrder Submission submitted? ordered_count orders_for].each do |word|
      expect(source).not_to include(word), "#{word} must not appear where the name is drawn"
    end
  end

  it "keeps the name out of the streams (AC-4.6)" do
    started = Game.start!(host: host_account, power: "england", name: "Quartzfield table")
    game = started.game

    expect(game.seat_status_message).not_to include("Quartzfield")
    expect(game.results_refresh_message).not_to include("Quartzfield")
  end
end
