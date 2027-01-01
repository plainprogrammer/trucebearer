require "rails_helper"

# The host columns and the host cookie have few readers. A "read" is a mention of the identifier in app/ outside the
# allowed files, so a new reader of either has to change this list and say why.
RSpec.describe "Who reads the host columns and cookie" do
  def mentions(pattern) = Rails.root.glob("app/**/*.{rb,erb}").select { |path| path.read.match?(pattern) }.map { |path| path.relative_path_from(Rails.root).to_s }.sort

  # account_deletion.rb reads it to find the games a deleted account hosts: it grants nothing with it.
  it("reads host_account_id for access in game_access.rb only (and the model files)") do
    expect(mentions(/host_account_id/)).to eq(%w[app/controllers/concerns/game_access.rb app/models/account.rb app/models/account_deletion.rb app/models/game.rb])
  end

  it("reads host_token_digest in game.rb only") { expect(mentions(/host_token_digest/)).to eq(%w[app/models/game.rb]) }

  it("reads the host_ cookie in game_access.rb only") { expect(mentions(/cookie_name\(:host/)).to eq(%w[app/controllers/concerns/game_access.rb]) }

  # Any other way to name a host_ cookie: cookie_name(:host, ...), a "host_..." or 'host_...' string, "host_#{id}", or the (?:host|seat)_ pattern.
  # The lines that match today are listed exactly. A bare :host_ is left out on purpose: it only matches :host_account (the association and
  # foreign key) and :host_history (an alias), never a cookie.
  HOST_COOKIE_NAMING = /cookie_name\(:host|["']host_|host_#\{|\(\?:host\|/

  def naming_lines
    Rails.root.glob("app/**/*.{rb,erb}").flat_map do |path|
      relative = path.relative_path_from(Rails.root).to_s
      path.each_line.reject { |line| line.strip.start_with?("#") }.select { |line| line.match?(HOST_COOKIE_NAMING) }.map { |line| [ relative, line.strip ] }
    end.sort
  end

  it "names a host_ cookie only in game_access.rb and on the NAME pattern line of resumable_games.rb" do
    expect(naming_lines).to eq([
      [ "app/controllers/concerns/game_access.rb", "def forget_host_cookie(game) = cookies.delete(cookie_name(:host, game.public_id))" ],
      [ "app/controllers/concerns/game_access.rb", "token = cookies.signed[cookie_name(:host, game.public_id)]" ],
      [ "app/controllers/concerns/resumable_games.rb", 'NAME = /\A(?:host|seat)_(.+)\z/' ]
    ])
  end
end
