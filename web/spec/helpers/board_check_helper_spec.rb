require "rails_helper"

# Spec 049 D14: the words of the seat page's board check.
RSpec.describe BoardCheckHelper, type: :helper do
  it "counts each noun on its own (D14)" do
    expect(helper.board_counts(1, 1)).to eq("1 unit and 1 supply center.")
    expect(helper.board_counts(0, 3)).to eq("0 units and 3 supply centers.")
  end

  it "lists supply centers by full name with the abbreviation, in the order given (D14)" do
    expect(helper.board_centers_words(%w[bre mar]).to_str.gsub(/<[^>]+>/, "")).to eq("Brest (BRE), Marseilles (MAR)")
  end
end
