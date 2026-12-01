require "rails_helper"

# Spec 121 D1, D2, FR-1: a game's optional name is cleaned in one place, limited to 40 characters, and a blank name is none.
RSpec.describe "A game's name", type: :model do
  describe "Game.clean_name (D2)" do
    {
      "Friday group" => "Friday group",
      "Dad's table" => "Dad's table",
      %(Tuesday "board" night) => %(Tuesday "board" night),
      "  Friday\t\nnight   group  " => "Friday night group",
      "Fri‮day" => "Friday",
      "Fri⁦day⁩" => "Friday",
      "Fri‎day" => "Friday",
      "Fri​day" => "Friday",
      "Fri\u0000day" => "Friday",
      "Fri\u001Bday" => "Friday",
      "Friday ​ group" => "Friday group",
      "a\u0085b" => "a b",
      "\u{1F468}‍\u{1F469}‍\u{1F467}" => "\u{1F468}‍\u{1F469}‍\u{1F467}"
    }.each do |typed, cleaned|
      it "turns #{typed.inspect} into #{cleaned.inspect}" do
        expect(Game.clean_name(typed)).to eq(cleaned)
      end
    end

    [ "", "   ", "\t\n", " ", "​", "‍", "‌", "́", "ㅤ", "­", "⠀", " ‍ ", nil, [ "x" ], { "a" => "b" }, 5 ].each do |typed|
      it "treats #{typed.inspect} as no name" do
        expect(Game.clean_name(typed)).to be_nil
      end
    end
  end

  describe "the attribute (D1)" do
    it "is cleaned on assignment" do
      expect(Game.new(name: "  Friday   group ").name).to eq("Friday group")
    end

    it "keeps a blank name as none" do
      expect(Game.new(name: "   ").name).to be_nil
      expect(Game.new(name: nil).name).to be_nil
    end

    it "accepts 40 characters, counted as characters and not bytes" do
      expect(Game.new(name: "x" * 40)).to be_valid
      expect(Game.new(name: "é" * 40)).to be_valid
      expect(Game.new(name: "\u{1F600}" * 40)).to be_valid
    end

    it "refuses 41 characters" do
      game = Game.new(name: "x" * 41)

      expect(game).not_to be_valid
      expect(game.errors[:name]).not_to be_empty
      expect(Game.new(name: "\u{1F600}" * 41)).not_to be_valid
    end

    it "is cut by no one: the cleaned name is what is stored" do
      expect(Game.start!(host: host_account, power: "england", name: "  Friday   group ").game.reload.name).to eq("Friday group")
    end
  end

  describe "Game.start! (D1)" do
    it "makes a game with no name when none is given" do
      expect(Game.start!(host: host_account, power: "england").game.name).to be_nil
    end

    it "stores the name it is given" do
      expect(Game.start!(host: host_account, power: "england", name: "Friday group").game.reload.name).to eq("Friday group")
    end

    it "stores no name for a name that is blank after cleaning" do
      expect(Game.start!(host: host_account, power: "england", name: "​ ").game.reload.name).to be_nil
    end
  end

  describe "the table's own check (D1)" do
    let(:game) { Game.start!(host: host_account, power: "england").game }

    it "refuses a name longer than 40 characters, even past the model" do
      expect { game.update_columns(name: "x" * 41) }.to raise_error(ActiveRecord::CheckViolation)
    end

    it "refuses an empty name, which the model would have turned into none" do
      expect { Game.connection.execute("UPDATE games SET name = '' WHERE id = #{game.id}") }.to raise_error(ActiveRecord::CheckViolation)
    end

    it "accepts none and a name of 1 to 40 characters" do
      expect { game.update_columns(name: nil) }.not_to raise_error
      expect { game.update_columns(name: "x") }.not_to raise_error
      expect { game.update_columns(name: "x" * 40) }.not_to raise_error
    end
  end
end
