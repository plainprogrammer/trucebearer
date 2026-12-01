require "rails_helper"

# Spec 043 AC-3.8: the host columns and the host cookie have few readers. A "read" is a mention of the identifier in app/ outside the
# allowed files, so a new reader of either has to change this list and say why.
RSpec.describe "Who reads the host columns and cookie" do
  def mentions(pattern) = Rails.root.glob("app/**/*.{rb,erb}").select { |path| path.read.match?(pattern) }.map { |path| path.relative_path_from(Rails.root).to_s }.sort

  it("reads host_account_id for access in game_access.rb only (and the model files)") do
    expect(mentions(/host_account_id/)).to eq(%w[app/controllers/concerns/game_access.rb app/models/account.rb app/models/game.rb])
  end

  it("reads host_token_digest in game.rb only") { expect(mentions(/host_token_digest/)).to eq(%w[app/models/game.rb]) }

  it("reads the host_ cookie in game_access.rb only") { expect(mentions(/cookie_name\(:host/)).to eq(%w[app/controllers/concerns/game_access.rb]) }
end
