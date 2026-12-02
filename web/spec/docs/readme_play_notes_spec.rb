require "rails_helper"

# The README tells an operator and a player what the app does between sessions. Each claim is held to the words it needs, so a rewrite
# of the README cannot drop it unnoticed. The rules themselves are in docs/behavior/.
RSpec.describe "The play notes in the README" do
  let(:readme) { File.read(Rails.root.join("README.md")) }
  let(:coming_back) { readme[/## Coming back to a game.*?(?=\n## |\z)/m].to_s }

  it "has a section for coming back to a game that says what the home page reads, how a lost seat is fixed and the time zone" do
    expect(coming_back).to include("signed").and include("reissu").and include("TRUCEBEARER_TIME_ZONE")
  end

  it "says in that section that a game can be named when it is created, and that a game with no name shows when it started" do
    expect(coming_back).to include("named when it is created").and include("shows when it started")
  end

  it "says in that section that a claimed seat is listed on the home page, and has its own paragraph on claiming a seat" do
    expect(coming_back).to include("claimed seat")
    expect(readme[/\*\*Claiming a seat\.\*\*.*$/].to_s).to include("home page")
  end

  it "says that a phone which missed a reveal is caught up, through the results channel" do
    expect(readme).to include("caught up").and include("ResultsChannel")
  end
end
