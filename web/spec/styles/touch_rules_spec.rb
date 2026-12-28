require "spec_helper"
require_relative "../support/stylesheets"

# docs/design-system.md, "Touch": tappable components don't select their text on a long press, and cards and rows show no link preview.
RSpec.describe "Touch rules in the stylesheets" do
  let(:tappable) { [ ".button", "button.power-tile", ".choice", ".segmented__label", "a.list__row", "button.list__row", "a.game-card", ".board-check summary" ] }
  let(:cards_and_rows) { [ "a.game-card", "a.list__row" ] }
  let(:rules) { Stylesheets.files.flat_map { |file| Stylesheets.rules(Stylesheets.read(file)) } }

  # The selectors of every rule that sets the property to none, one entry per selector.
  def selectors_setting(property)
    rules.select { |_, body| Stylesheets.declarations(body).any? { |name, value, _| name == property && value == "none" } }
         .flat_map { |selector, _| selector.split(",").map(&:strip) }
  end

  it "turns off text selection on exactly the tappable components, with the WebKit spelling beside the standard one" do
    expect(selectors_setting("user-select")).to match_array(tappable)
    expect(selectors_setting("-webkit-user-select")).to match_array(tappable)
  end

  it "turns off the link preview on exactly the cards and rows" do
    expect(selectors_setting("-webkit-touch-callout")).to match_array(cards_and_rows)
  end

  it "gives no text field either, and no element selector or universal rule" do
    chosen = selectors_setting("user-select") + selectors_setting("-webkit-user-select") + selectors_setting("-webkit-touch-callout")

    expect(chosen.grep(/input|textarea|select|\.control|\*|\A(?:html|body|a|button)\z/)).to be_empty
  end

  it "declares each property in one rule, so the stylesheet pays for it once" do
    css = Stylesheets.files.map { |file| Stylesheets.read(file) }.join("\n")

    %w[user-select -webkit-user-select -webkit-touch-callout].each do |property|
      expect(css.scan(/(?<![\w-])#{Regexp.escape(property)}\s*:/).size).to eq(1), "#{property} must be declared in exactly one rule"
    end
  end
end
