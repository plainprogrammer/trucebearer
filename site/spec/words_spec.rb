RSpec.describe "the words rule" do
  %w[index.html 404.html].each do |path|
    it "names the game only in the description and the disclaimer of #{path}" do
      rest = BuiltSite.for(:filled).page(path).without("description").without("disclaimer")
      expect(rest.html).not_to match(/diplomacy/i)
    end

    it "never calls Trucebearer official, licensed or authorized in #{path}" do
      rest = BuiltSite.for(:filled).page(path).without("disclaimer")
      expect(rest.html).not_to match(/\b(official|licensed|authorized)\b/i)
    end
  end
end
