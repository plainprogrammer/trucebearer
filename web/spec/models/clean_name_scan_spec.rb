require "rails_helper"

# The cleaning rules live in one file, so the two kinds of name can never drift (spec 042 AC-11.3).
RSpec.describe "Where a name is cleaned" do
  root = Rails.root
  rules = /\\p\{Cf\}|\\u115F|\\u3164|\\uFFA0|\\u2800|\\u200C/

  it "holds the rules in app/models/clean_name.rb and nowhere else in the app" do
    files = Dir[root.join("{app,lib,config}/**/*.{rb,rake,erb}")].map { |path| Pathname(path).relative_path_from(root).to_s }
    holders = files.select { |file| File.read(root.join(file)).match?(rules) }

    expect(holders).to eq([ "app/models/clean_name.rb" ])
  end

  it "has Game and Account call it, and neither define a cleaning of its own" do
    expect(File.read(root.join("app/models/game.rb"))).to include("CleanName.call")
    expect(File.read(root.join("app/models/account.rb"))).to include("CleanName.call")
  end
end
