require "rails_helper"

# One implementation cleans a game's name and an account's (spec 042 D1, AC-4.10, AC-11.3; the rules are in docs/behavior/games-and-joining.md, "The game name").
RSpec.describe CleanName do
  # Inputs of the game name's own examples, so the move changes no behaviour.
  cleaned = {
    "Friday group" => "Friday group",
    "Dad's table" => "Dad's table",
    "  Friday\t\nnight   group  " => "Friday night group",
    "Fri\u202Eday" => "Friday",
    "Fri\u200Bday" => "Friday",
    "Fri\u0000day" => "Friday",
    "Friday \u200B group" => "Friday group",
    "a\u0085b" => "a b",
    "\u{1F468}\u200D\u{1F469}\u200D\u{1F467}" => "\u{1F468}\u200D\u{1F469}\u200D\u{1F467}"
  }
  none = [ "", "   ", "\t\n", "\u200B", "\u200D", "\u0301", "ㅤ", "⠀", nil ]
  not_text = [ [ "x" ], { "a" => "b" }, 5 ] # Active Record turns these into text before the model runs, so the controller cleans the raw parameter first

  it "keeps the limit at 40, the number the database checks say" do
    expect(CleanName::LIMIT).to eq(40)
    expect(Game::NAME_LIMIT).to eq(CleanName::LIMIT)
  end

  cleaned.each do |typed, expected|
    it "turns #{typed.inspect} into #{expected.inspect}, for a game and for an account alike" do
      expect(CleanName.call(typed)).to eq(expected)
      expect(Game.clean_name(typed)).to eq(expected)
      expect(Account.new(email: "a@example.org", name: typed).name).to eq(expected)
    end
  end

  none.each do |typed|
    it "treats #{typed.inspect} as no name, for a game and for an account alike" do
      expect(CleanName.call(typed)).to be_nil
      expect(Game.clean_name(typed)).to be_nil
      expect(Account.new(email: "a@example.org", name: typed).name).to be_nil
    end
  end

  not_text.each do |typed|
    it "treats #{typed.inspect} as no name when the controller cleans the raw parameter, as a game's and an account's both do" do
      expect(CleanName.call(typed)).to be_nil
      expect(Game.clean_name(typed)).to be_nil
    end
  end

  it "lets the database refuse a name over 40 characters, for an account as for a game" do
    expect(Account.new(email: "a@example.org", name: "x" * 41)).not_to be_valid
    expect(Account.new(email: "a@example.org", name: "x" * 40)).to be_valid
  end
end
