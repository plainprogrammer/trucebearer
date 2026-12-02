require "rails_helper"
require "json"
require "tmpdir"

# The navigation rules the native shell may fetch (docs/behavior/native-shells.md, "The address" and "The served rules"): one JSON
# document, the same for every client, with no session, no cookie and no redirect.
RSpec.describe "The native path configuration", type: :request do
  let(:address) { "/native/path-configuration/v1.json" }
  let(:document) { JSON.parse(response.body) }
  around { |example| with_passphrase { example.run } }

  describe "who may fetch it" do
    it "answers 200 JSON to a request with no cookie and no user agent" do
      get address, headers: { "User-Agent" => "" }

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("application/json")
      expect(document.keys).to include("settings", "rules")
    end

    it "is not a redirect, and never mentions sign-in" do
      get address

      expect(response).to have_http_status(:ok)
      expect(response.headers["Location"]).to be_nil
      expect(response.body.downcase).not_to include("sign-in", "sign in")
    end

    it "is not turned away for a browser the pages turn away" do
      old_browser = { "User-Agent" => "Mozilla/5.0 (Windows NT 6.1) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/40.0.2214.93 Safari/537.36" }

      get "/", headers: old_browser
      expect(response).to have_http_status(:not_acceptable) # the page is blocked, so this request means something

      get address, headers: old_browser
      expect(response).to have_http_status(:ok)
    end

    it "answers a host, a seat holder, a forged account cookie and a stranger the same bytes, and sets no cookie" do
      created = create_game(power: "germany")
      id = created.game.public_id
      token = created.game.take_seat!("france").last
      seat = open_session.tap { |session| session.get "/games/#{id}/seat-link", params: { token: token } }
      forged = open_session.tap { |session| session.cookies["account_session"] = "forged" }
      viewers = [ created.session, seat, forged, open_session ]

      expect(created.session.cookies.to_hash.keys).to include("account_session")
      expect(seat.cookies.to_hash.keys.grep(/\Aseat_/)).not_to be_empty
      answers = viewers.map do |session|
        session.get address
        expect(session.response.headers["Set-Cookie"]).to be_nil
        [ session.response.status, session.response.body, session.response.headers["ETag"] ]
      end
      expect(answers.uniq.size).to eq(1)
      expect(forged.cookies["account_session"]).to eq("forged") # a forged cookie is neither read nor deleted
    end

    it "gives a browser with a live session cookie and a pending flash the stranger's tag and no Set-Cookie" do
      created = create_game(power: "germany")
      host = created.session
      # A note that is too long is refused with a banner flash, and the redirect is not followed, so the flash is still pending.
      host.post "/games/#{created.game.public_id}/phases/1/board-flag", params: { flag: { note: "x" * (BoardFlag::NOTE_LIMIT + 1) } }
      expect(host.response).to have_http_status(:see_other)
      expect(host.flash[:banner]).to be_present
      expect(host.cookies[Rails.application.config.session_options[:key]]).to be_present # the live Rails session cookie
      stranger = open_session.tap { |session| session.get address }

      host.get address

      expect(host.response.headers["Set-Cookie"]).to be_nil
      expect(host.response.headers["ETag"]).to eq(stranger.response.headers["ETag"])
    end
  end

  describe "where it is" do
    it "answers only at the one address" do
      %w[/native/path-configuration/v1 /native/path-configuration/v1.html /native/path-configuration/v2.json
         /native/path-configuration.json /path-configuration.json].each do |path|
        get path
        expect(response).to have_http_status(:not_found), path
      end
      post address
      expect(response).to have_http_status(:not_found)
    end

    it "gives the JSON to a request that asks for HTML" do
      get address, headers: { "Accept" => "text/html" }

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("application/json")
    end

    it "leaves the pages a shell starts from as they were, and is named nowhere else in app/ or config/" do
      get "/up"
      expect(response).to have_http_status(:ok)
      get "/"
      expect(response).to have_http_status(:ok)

      needle = "native/path-configuration/v1"
      allowed = %w[config/routes.rb]
      files = Dir.glob(Rails.root.join("{app,config}/**/*")).select { |path| File.file?(path) && File.extname(path) != ".json" }
      named = files.map { |path| Pathname(path).relative_path_from(Rails.root).to_s }.select { |path| File.read(Rails.root.join(path)).include?(needle) }
      expect(named - allowed).to be_empty
    end

    it "reads nothing under the native shells' folder and points at nothing there" do
      folder = "mob" + "ile/" # built from pieces, so this file does not hold the word it forbids
      own = %w[spec/support/native_pages.rb docs/behavior/native-shell*.md].flat_map { |path| Dir.glob(Rails.root.join(path)) }
      files = (own + Dir.glob(Rails.root.join("{app,config,lib,bin}/**/*"))).select { |path| File.file?(path) }.map { |path| Pathname(path) }

      expect(own.size).to eq(2)
      expect(files.select { |path| path.read.include?(folder) }).to be_empty
    end
  end

  describe "the document" do
    before { get address }

    it "has the path configuration's shape" do
      expect(document["settings"]).to be_a(Hash)
      expect(document["rules"]).to be_an(Array).and be_present
      document["rules"].each do |rule|
        expect(rule["patterns"]).to be_an(Array).and be_present
        expect(rule["patterns"]).to all(be_a(String))
        expect(rule["properties"]).to be_a(Hash)
      end
    end

    it "starts with the catch-all and carries the start page's rule" do
      first = document["rules"].first
      start = document["rules"].find { |rule| rule["patterns"] == [ "^/$" ] }

      expect(first["patterns"]).to eq([ ".*" ])
      expect(first["properties"]).to include("context" => "default")
      expect(start["properties"]).to include("presentation" => "replace_root")
    end

    it "uses only regular-expression syntax both platforms read the same way" do
      patterns = document["rules"].flat_map { |rule| rule["patterns"] }

      forbidden = { "look-around, a named group or an inline flag" => /\(\?[^:]/, "a back-reference or an escape the platforms do not share" => /\\[1-9AzZpPhHRGk]/,
                    "a counted quantifier" => /\{\d/, "a lazy or possessive quantifier" => /[*+}][?+]/ }
      patterns.each do |pattern|
        expect { Regexp.new(pattern) }.not_to raise_error
        forbidden.each { |what, syntax| expect(pattern).not_to match(syntax), "#{what} is not shared by both platforms: #{pattern}" }
      end
    end
  end

  describe "caching" do
    it "may be kept by a shared cache for five minutes, and varies on nothing" do
      get address
      cache = response.headers["Cache-Control"]

      expect(cache).to include("public").and include("max-age=300")
      expect(cache).not_to include("no-store")
      expect(cache).not_to include("private")
      expect(response.headers["Vary"].to_s.downcase).not_to include("cookie")
    end

    it "answers its own tag with 304 and no body, and an old tag with the whole document" do
      get address
      tag = response.headers["ETag"]
      expect(tag).to start_with("W/")

      get address, headers: { "If-None-Match" => tag }
      expect(response).to have_http_status(:not_modified)
      expect(response.body).to be_empty
      expect(response.headers["Cache-Control"]).to include("public")

      get address, headers: { "If-None-Match" => 'W/"stale"' }
      expect(response).to have_http_status(:ok)
      expect(JSON.parse(response.body)).to include("rules")
    end

    it "changes its tag when the document changes" do
      get address
      before = response.headers["ETag"]
      other = JSON.generate("settings" => {}, "rules" => [ { "patterns" => [ ".*" ], "properties" => { "context" => "default" } } ]).freeze

      stub_const("NativePathConfigurationsController::BODY", other)
      get address

      expect(response.headers["ETag"]).not_to eq(before)
    end

    it "answers HEAD with 200, the same headers and no body" do
      get address
      from_get = response.headers.values_at("ETag", "Cache-Control", "Content-Type")

      head address

      expect(response).to have_http_status(:ok)
      expect(response.headers.values_at("ETag", "Cache-Control", "Content-Type")).to eq(from_get)
      expect(response.body).to be_empty
    end
  end

  describe ".load_document" do
    def with_file(text)
      Dir.mktmpdir do |dir|
        path = Pathname(dir).join("rules.json")
        path.write(text) if text
        yield path
      end
    end

    it "returns the file's text, frozen, when it is an object with a rules list" do
      with_file('{"settings":{},"rules":[]}') do |path|
        body = NativePathConfigurationsController.load_document(path)

        expect(body).to eq('{"settings":{},"rules":[]}')
        expect(body).to be_frozen
      end
    end

    it "raises for a missing file, so the boot stops instead of a request failing" do
      with_file(nil) { |path| expect { NativePathConfigurationsController.load_document(path) }.to raise_error(Errno::ENOENT) }
    end

    it "raises for text that is not JSON" do
      with_file("{ nope") { |path| expect { NativePathConfigurationsController.load_document(path) }.to raise_error(JSON::ParserError) }
    end

    it "raises for JSON that is not an object with a rules list" do
      [ "[]", '{"rules":1}', '{"settings":{}}', "3" ].each do |text|
        with_file(text) { |path| expect { NativePathConfigurationsController.load_document(path) }.to raise_error(ArgumentError, /rules list/), text }
      end
    end
  end
end
