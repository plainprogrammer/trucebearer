require "rails_helper"
require "json"
require_relative "../support/native_pages"

# The served navigation rules and the routes they name (docs/behavior/native-shells.md, "Keeping the rules in step with the routes").
# The table and the checker are in spec/support/native_pages.rb; this file runs them on the app's real routes and on made-up ones.
RSpec.describe "The served navigation rules and the app's routes" do
  let(:rules) { JSON.parse(NativePathConfigurationsController::BODY)["rules"] }
  let(:pages) { NativePages.app_pages }

  def page(key, path) = NativePages::Page.new(key: key, path: path)

  describe "the real routes" do
    it "classifies every GET route of the app, and says where to classify one that is not" do
      expect(NativePages.unclassified(pages, NativePages::PAGES)).to be_empty
    end

    it "names no route that does not exist, so a renamed or removed route fails until the table follows it" do
      expect(NativePages.stale(pages, NativePages::PAGES)).to be_empty
    end

    it "has every pattern, and every alternative of one, match the path of a GET route" do
      expect(NativePages.dead_patterns(pages, rules, NativePages::PAGES)).to be_empty
    end

    it "resolves every page to what the table says: a sheet opens as one, a push and the start page do not" do
      expect(NativePages.misresolved(pages, rules, NativePages::PAGES)).to be_empty
    end

    it "gives the same answer with a trailing slash and with a query string, for sheets and pushes" do
      sheet = pages.find { |item| NativePages::PAGES[item.key] == :sheet }
      push = pages.find { |item| NativePages::PAGES[item.key] == :push }

      [ sheet, push ].each do |item|
        kind = NativePages::PAGES[item.key]
        [ item.path, "#{item.path}/", "#{item.path}?draft%5Bkind%5D=support" ].each do |target|
          expect(NativePages.kind_of(NativePages.resolve(rules, target))).to eq(kind), target
        end
      end
    end

    it "leaves the framework's routes and the cable mount out of the pages" do
      expect(pages.map(&:key).grep(%r{\AGET /rails/|historical_location})).to be_empty
    end

    it "calls this document's route, the association file, the health check, the manifest and the style guide not pages, and the root the start page" do
      %w[/native/path-configuration/v1.json /.well-known/apple-app-site-association /up /manifest.json /styleguide].each { |path| expect(NativePages::PAGES["GET #{path}"]).to eq(:not_a_page), path }
      expect(NativePages::PAGES["GET /"]).to eq(:start)
    end

    it "marks the sheets the shell's rules name, and no more" do
      expect(NativePages::PAGES.select { |_key, kind| kind == :sheet }.size).to eq(14)
    end
  end

  describe "the checker, on made-up routes and rules" do
    let(:rule) { ->(patterns, properties) { { "patterns" => patterns, "properties" => properties } } }
    let(:catch_all) { rule.call([ ".*" ], { "context" => "default" }) }
    let(:sheet_rule) { rule.call([ "^/games/new/?(\\?.*)?$" ], { "context" => "modal" }) }
    let(:made_up) { [ page("GET /games/new", "/games/new"), page("GET /games/:public_id", "/games/1") ] }
    let(:table) { { "GET /games/new" => :sheet, "GET /games/:public_id" => :push } }

    it "finds nothing wrong with rules that match" do
      expect(NativePages.problems(pages: made_up, rules: [ catch_all, sheet_rule ], table: table)).to be_empty
    end

    it "reports a route nobody classified, naming it and where to classify it" do
      found = NativePages.unclassified(made_up + [ page("GET /games/:public_id/archive", "/games/1/archive") ], table)

      expect(found.size).to eq(1)
      expect(found.first).to include("GET /games/:public_id/archive").and include("spec/support/native_pages.rb")
    end

    it "reports a table entry whose route is gone" do
      expect(NativePages.stale(made_up, table.merge("GET /games/:public_id/close" => :sheet)).first).to include("GET /games/:public_id/close")
    end

    it "reports a pattern left for a renamed route" do
      renamed = rule.call([ "^/games/[^/]+/host/close/?(\\?.*)?$" ], { "context" => "modal" })

      expect(NativePages.dead_patterns(made_up, [ catch_all, sheet_rule, renamed ]).first).to include("host/close")
    end

    it "reports one alternative of a pattern that matches no route" do
      pages_with_reveal = made_up + [ page("GET /games/:public_id/reveal", "/games/1/reveal") ]
      grouped = rule.call([ "^/games/[^/]+/(reveal|draw)/?(\\?.*)?$" ], { "context" => "modal" })
      found = NativePages.dead_patterns(pages_with_reveal, [ catch_all, grouped ], table.merge("GET /games/:public_id/reveal" => :sheet))

      expect(found.size).to eq(1)
      expect(found.first).to include("draw")
    end

    it "reports a sheet pattern that matches only a page that is not a sheet" do
      health = rule.call([ "^/up/?(\\?.*)?$" ], { "context" => "modal" })
      found = NativePages.dead_patterns(made_up + [ page("GET /up", "/up") ], [ catch_all, health ], table.merge("GET /up" => :not_a_page))

      expect(found.first).to include("^/up")
    end

    it "reports a sheet that has no rule, so a new confirmation page nobody wrote a pattern for fails" do
      found = NativePages.misresolved(made_up, [ catch_all ], table)

      expect(found.size).to eq(3) # bare, with a trailing slash and with a query string
      expect(found).to all(include("GET /games/new").and(include("sheet")))
    end

    it "reports a rule left behind for a page that is now a push" do
      found = NativePages.misresolved(made_up, [ catch_all, sheet_rule ], table.merge("GET /games/new" => :push))

      expect(found.first).to include("GET /games/new").and include("push")
    end

    it "reports a sheet pattern that is looser than its page and so catches a push" do
      loose = rule.call([ "^/games/.*$" ], { "context" => "modal" })
      found = NativePages.misresolved(made_up, [ catch_all, loose ], table)

      expect(found).not_to be_empty
      expect(found).to all(include("GET /games/:public_id"))
    end

    it "does not ask a not-a-page route for a rule" do
      expect(NativePages.misresolved(made_up + [ page("GET /up", "/up") ], [ catch_all, sheet_rule ], table.merge("GET /up" => :not_a_page))).to be_empty
    end

    it "fails loudly for a route its sample path does not reach, and says to give it a sample of its own" do
      route = Struct.new(:verb, :path, :defaults, :required_parts).new("GET", Struct.new(:spec).new("/things/:code"), { controller: "things", action: "show" }, [ :code ])
      router = Struct.new(:answer) { def recognize_path(*) = answer }.new({ controller: "things", action: "new" })

      expect { NativePages.sample_path(route, router) }.to raise_error(/GET \/things\/:code.*its own sample/)
    end

    it "builds a sample path from the real router for a route with a constraint, and for the pair games/new and games/:id" do
      keys = pages.to_h { |item| [ item.key, item.path ] }

      expect(keys["GET /games/new"]).to eq("/games/new")
      expect(keys["GET /games/:public_id"]).to eq("/games/1")
      expect(keys["GET /account/passkeys/:id/remove"]).to eq("/account/passkeys/1/remove")
    end
  end
end
