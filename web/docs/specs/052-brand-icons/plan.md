# Plan 052: Brand icons and the web app manifest

**Spec:** `web/docs/specs/052-brand-icons/spec.md` (v1.1.0, approved at Gate A)
**Plan version:** 1.0.1 (changed after the Opus review: verdict approve with changes, no blocking finding; the changes are listed in the last section)
**Base:** `main` at 37972f5 (merged in; #137 landed, with its edit to `docs/design-system.md`). The stylesheets stand at 32,248 of 32,768 bytes and this plan does not touch them.
**Branch:** `web/52-brand-icons`
**Created:** 2026-11-29

## Global Constraints

- Web side only. Nothing under `adjudicator/`, `assets/`, `.github/` or the root files changes (`git diff --name-only main...HEAD` lists only `web/` paths). The root `NOTICE` line is #130's.
- Test first, RSpec. Each phase writes its specs before its code and runs them red. A spec that earlier code already satisfies is shown able to fail by a scratch edit, reverted before the commit.
- No new dependency, no migration, no CSS, no JavaScript, no model. No new setting or environment variable.
- Words: the game's name appears nowhere under `app/`, `lib/` or `spec/` (`spec/styles/words_spec.rb` scans them, and the new manifest description is under `app/`, so it covers AC-3.5's name clause).
- Commit messages are plain imperative sentences ending with the `Co-Authored-By:` line the session's attribution gives (Claude Sonnet 5.5). One git operation per shell call. No force-push. `main` comes in by merge. Push and fetch over https with the gh credential helper (pre-approved).
- Run everything from `web/`. Never two test runs at once in this worktree. Do not touch `.env` files, `config/master.key` or `config/credentials*`.
- Nothing in `app/`, `lib/` or `config/` may contain the text `assets/brand` (AC-2.4), comments included.

## Goal

The layout's head links the brand favicon (`.ico` and SVG), the apple-touch icon, the manifest and the theme color; `/manifest.json` is a real manifest from the brand package's values; the seven brand files in `web/public/` are byte-identical to `assets/brand/rails/public/`; the five static error pages carry the favicon links; `web/NOTICE` names the copies; and specs prove each.

## Gates checked

- **Simplicity:** three parts. The layout head with one route, the manifest template with the seven files, the specs. No controller (Rails' own `Rails::PwaController`), no helper, no model.
- **Anti-abstraction:** the head tags and the manifest are written out literally, and `pwa_manifest_path` is the only helper. One support module (`spec/support/brand_icons.rb`) holds the seven names and the expected link tuples that three specs share; it is spec code, not app code.
- **Integration-first:** Phase 1 writes the first test (AC-1.1) and the route-table specs before any edit. The files and the manifest contract are specs (Phases 2 and 3) before their code.

## Files

| Create or change | Responsibility |
|---|---|
| `config/routes.rb` (change) | The manifest route, `get "manifest.json"` (D3); the service-worker line stays commented and is reworded |
| `app/views/layouts/application.html.erb` (change) | The five tags of D5; `apple-mobile-web-app-capable` removed |
| `app/views/pwa/manifest.json.erb` (change) | The manifest of D4 |
| `public/favicon.ico`, `icon.svg`, `icon.png`, `icon-192.png`, `icon-maskable-192.png`, `icon-maskable-512.png`, `apple-touch-icon.png` (create or replace) | Copies of `assets/brand/rails/public/` (D1) |
| `public/400.html`, `404.html`, `406-unsupported-browser.html`, `422.html`, `500.html` (change) | Two favicon lines each (D6) |
| `NOTICE` (change) | The sentence naming the seven copies (D2) |
| `docs/design-system.md` (change) | The section "Brand icons and the manifest" (D8) |
| `spec/support/brand_icons.rb` | `BrandIcons`: the seven names, the expected link tuples, a PNG-size reader |
| `spec/support/secrecy_routes.rb` (change) | Classify `GET /manifest.json` (D10) |
| `spec/requests/brand_head_spec.rb` | Stories 1 and 4, and the static pages of Story 5 |
| `spec/requests/manifest_spec.rb` | Story 3; the route ACs AC-1.4 and AC-3.7 |
| `spec/requests/brand_files_spec.rb` | AC-1.3, AC-2.5 |
| `spec/assets/brand_icons_spec.rb` | Story 2 (D7) |
| `spec/docs/brand_notice_spec.rb` | Story 6, AC-6.1, AC-6.4 |
| `docs/specs/052-brand-icons/plan.md` | This plan |

## Phase 1: The head and the route (the first test)

**Implements:** D3 (route), D5, D10. **Satisfies:** AC-1.1, AC-1.2, AC-1.4, AC-1.5, AC-1.6, AC-3.7, AC-4.1 to AC-4.6, AC-7.1.

The head tags and the route land together, because the manifest link is written with the route's helper. The files they point at arrive in Phase 2, so no spec here requests them.

### 1.1 The support module

```ruby
# spec/support/brand_icons.rb
# Spec 052: what the brand icons are, shared by the head, the manifest and the byte specs.
module BrandIcons
  NAMES = %w[favicon.ico icon.svg icon.png icon-192.png icon-maskable-192.png icon-maskable-512.png apple-touch-icon.png].freeze
  # [rel, href, type, sizes] of the two favicon links, as the layout and the static pages write them (D5, D6).
  ICO_LINK = [ "icon", "/favicon.ico", nil, "16x16 32x32 48x48" ].freeze
  SVG_LINK = [ "icon", "/icon.svg", "image/svg+xml", nil ].freeze
  APPLE_LINK = [ "apple-touch-icon", "/apple-touch-icon.png", nil, nil ].freeze
  MANIFEST_LINK = [ "manifest", "/manifest.json", nil, nil ].freeze
  THEME = "#22262B".freeze

  def self.links(head) = head.css("link").map { |link| [ link["rel"], link["href"], link["type"], link["sizes"] ] }

  # "192x192" from a PNG's header: width and height are the two big-endian 32-bit numbers at bytes 16 to 23.
  def self.png_size(path)
    width, height = File.binread(path, 8, 16).unpack("N2")
    "#{width}x#{height}"
  end
end
```

### 1.2 Specs first (red)

```ruby
# spec/requests/brand_head_spec.rb
require "rails_helper"
require_relative "../support/brand_icons"

# Spec 052 Stories 1 and 4 (and 5 for the static pages): the head links the brand icons, the manifest and the theme color on every page the layout draws.
RSpec.describe "The brand head", type: :request do
  around { |example| with_passphrase { example.run } }

  def expect_brand_head(response, label)
    head = Nokogiri::HTML5(response.body).at_css("head")
    links = BrandIcons.links(head)

    [ BrandIcons::ICO_LINK, BrandIcons::SVG_LINK, BrandIcons::APPLE_LINK, BrandIcons::MANIFEST_LINK ].each do |link|
      expect(links.count(link)).to eq(1), "#{label}: #{link.compact.inspect} appears #{links.count(link)} times"
    end
    expect(head.css("meta[name=theme-color]").map { |meta| meta["content"] }).to eq([ BrandIcons::THEME ]), "#{label}: theme-color"
    expect(links.select { |link| link[1] == "/icon.png" }).to be_empty, "#{label}: a link still points at /icon.png"
    expect(head.css("link[rel=icon][type='image/png']")).to be_empty, "#{label}: a png icon link"
    expect(head.at_css("meta[name=apple-mobile-web-app-capable]")).to be_nil, "#{label}: apple-mobile-web-app-capable"
    expect(head.at_css("meta[name=application-name]")["content"]).to eq("Trucebearer")
    expect(head.at_css("meta[name=mobile-web-app-capable]")).not_to be_nil
  end

  it "links the icons, the manifest and the theme color on the home page, and drops the old links (AC-1.1, AC-1.2, AC-1.6)" do
    get "/"
    expect(response).to have_http_status(:ok)
    expect_brand_head(response, "/")
  end

  it "registers no service worker (AC-1.5)" do
    get "/"
    expect(response.body).not_to match(/serviceWorker|service-worker/)
  end

  it "is on the forms, the About page and the style guide (AC-4.1)" do
    %w[/ /games/new /join /about /styleguide].each do |path|
      get path
      expect_brand_head(response, path)
    end
  end

  it "is on the 403 that POST /games gives when games are turned off (AC-4.2)" do
    original = ENV["TRUCEBEARER_PASSPHRASE"]
    ENV["TRUCEBEARER_PASSPHRASE"] = nil
    post "/games", params: { passphrase: "anything", power: "england" }

    expect(response).to have_http_status(:forbidden)
    expect_brand_head(response, "the 403")
  ensure
    ENV["TRUCEBEARER_PASSPHRASE"] = original
  end

  it "is on the stranger 404 page (AC-4.3)" do
    created = create_game
    open_session.tap do |session|
      session.get "/games/#{created.game.public_id}"
      expect(session.response).to have_http_status(:not_found)
      expect_brand_head(session.response, "the stranger page")
    end
  end

  it "is on the too-many-tries page (AC-4.5)" do
    address = { "REMOTE_ADDR" => "203.0.113.52" }
    10.times { post "/games", params: { passphrase: "wrong", power: "england" }, headers: address }
    post "/games", params: { passphrase: "wrong", power: "england" }, headers: address

    expect(response).to have_http_status(:too_many_requests)
    expect_brand_head(response, "the too-many page")
  end

  it "is on a seat page, the host page and every swept page the layout draws, at least twelve (AC-4.4)" do
    created = create_game
    game = created.game
    context = SecrecyRoutes::Context.new(id: game.public_id, code: game.join_code, host_token: created.host_token, france_token: "unused")
    checked = 0

    SecrecyRoutes.sweeps(context).each do |label, sweep|
      created.session.get sweep[:path]
      next unless created.session.response.body.include?('<body class="app">')

      expect_brand_head(created.session.response, "#{label} #{sweep[:path]}")
      checked += 1
    end

    expect(checked).to be >= 12
  end

  it "has exactly the layouts the head edit covers (AC-4.6)" do
    layouts = Dir.children(Rails.root.join("app/views/layouts")).sort
    expect(layouts).to eq(%w[application.html.erb mailer.html.erb mailer.text.erb])
  end
end
```

```ruby
# spec/requests/manifest_spec.rb  (Phase 1 part: the routes; Phase 3 adds the content)
require "rails_helper"

# Spec 052 Story 3 and AC-1.4: the manifest is served from one route and the service worker has none.
RSpec.describe "The manifest routes", type: :request do
  it "names a manifest route and no service-worker route (AC-1.4)" do
    names = Rails.application.routes.routes.map(&:name).compact
    targets = Rails.application.routes.routes.map { |route| route.defaults.values_at(:controller, :action).join("#") }

    expect(names).to include("pwa_manifest")
    expect(names).not_to include("pwa_service_worker")
    expect(targets).not_to include("rails/pwa#service_worker")
  end

  it "recognizes /manifest.json and nothing without the extension, and no service worker (AC-3.7)" do
    expect(Rails.application.routes.recognize_path("/manifest.json")).to include(controller: "rails/pwa", action: "manifest")
    %w[/manifest /service-worker /service-worker.js].each do |path|
      expect { Rails.application.routes.recognize_path(path) }.to raise_error(ActionController::RoutingError), path
      get path
      expect(response).to have_http_status(:not_found), path
    end
  end
end
```

`SecrecyRoutes` guard (existing `order_secrecy_spec.rb`, "classifies every route") goes red once the route exists and is unclassified (AC-7.1). Run `bundle exec rspec spec/requests/brand_head_spec.rb spec/requests/manifest_spec.rb`: the head spec fails on the missing tags, the route spec on `pwa_manifest`.

### 1.3 Code (green)

`config/routes.rb`, replacing lines 73 to 75 (the generator's comment "Render dynamic PWA files ..." and its two commented routes):

```ruby
  # The web app manifest (spec 052 D3), served as JSON from /manifest.json by the framework's PWA controller. There is no service
  # worker on purpose: nothing registers one, and its route stays out until a spec decides what the app may do offline.
  # get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker
  get "manifest.json" => "rails/pwa#manifest", as: :pwa_manifest, defaults: { format: :json }, format: false
```

`app/views/layouts/application.html.erb`: replace the PWA comment, the commented manifest line and the three icon links (lines 14 to 19 of the file as it stands) with the block below, then delete the `apple-mobile-web-app-capable` meta (line 6):

```erb
    <link rel="icon" href="/favicon.ico" sizes="16x16 32x32 48x48">
    <link rel="icon" href="/icon.svg" type="image/svg+xml">
    <link rel="apple-touch-icon" href="/apple-touch-icon.png">
    <%= tag.link rel: "manifest", href: pwa_manifest_path %>
    <meta name="theme-color" content="#22262B">
```

`spec/support/secrecy_routes.rb`, in `APP` after the `GET /about` entry:

```ruby
    "GET /manifest.json" => { shows: :none, revealed: :none, sweep: ->(_c) { "/manifest.json" }, why: "the web app manifest: static, the same for every viewer, no cookie (spec 052)" },
```

Run the three specs and `spec/requests/order_secrecy_spec.rb`, `spec/requests/footer_spec.rb`, `spec/requests/layout_spec.rb`. The invariance sweep now requests `/manifest.json` as six viewers; it compares only the three game cookies and the body, so a JSON body needs nothing changed. No existing spec is edited to make room (AC-7.3). Commit: "Link the brand icons and the manifest from the layout head".

**Verification:** the Phase 1 specs pass; `grep -n "icon.png" app/views/layouts/application.html.erb` finds nothing (the manifest template keeps `/icon.png` as its 512-pixel icon).

Three specs of this phase pass before any code (AC-1.5, AC-4.6, and the route-table half of AC-3.7 once the route exists). Each is shown able to fail by a scratch edit, reverted before the commit: AC-1.5 with `<script>navigator.serviceWorker</script>` in the layout, AC-4.6 with an empty `app/views/layouts/extra.html.erb`, AC-3.7 with a temporary `get "manifest"` route.

## Phase 2: The seven files (Story 2)

**Implements:** D1, D7. **Satisfies:** AC-1.3, AC-2.1 to AC-2.6.

### 2.1 Specs first (red)

```ruby
# spec/assets/brand_icons_spec.rb
require "spec_helper"
require "tmpdir"
require_relative "../support/brand_icons"

# Spec 052 Story 2 (D7): web/public holds the brand package's icons, byte for byte, and no other image file.
RSpec.describe "The brand icons (spec 052 Story 2)" do
  web = File.expand_path("../..", __dir__)
  masters = File.expand_path("../assets/brand/rails/public", web)
  copies = File.join(web, "public")
  names = BrandIcons::NAMES

  # The names in the list whose bytes differ between two folders, or that are missing from either (AC-2.6).
  differing = lambda do |from, to, list|
    list.reject do |name|
      a = File.join(from, name)
      b = File.join(to, name)
      File.file?(a) && File.file?(b) && File.binread(a) == File.binread(b)
    end
  end

  it "can see the brand package (the whole repository is checked out locally and in CI) (AC-2.3)" do
    expect(Dir.exist?(masters)).to be(true)
    expect(names.select { |name| File.file?(File.join(masters, name)) }).to eq(names)
  end

  names.each do |name|
    it "keeps #{name} identical to the brand package's (AC-2.1)" do
      expect(differing.call(masters, copies, [ name ])).to eq([])
    end
  end

  it "has no other image file directly in public/ (AC-2.2)" do
    images = Dir.children(copies).select { |file| File.file?(File.join(copies, file)) && file.match?(/\.(png|svg|ico)\z/i) }
    expect(images.sort).to eq(names.sort)
  end

  it "never reads the brand folder at run time (AC-2.4)" do
    files = Dir.glob(File.join(web, "{app,lib,config}/**/*")).select { |f| File.file?(f) && File.extname(f) != ".woff2" }
    hits = files.select { |f| File.binread(f).force_encoding("UTF-8").scrub.include?("assets/brand") }
    expect(hits).to be_empty, hits.join(", ")
  end

  it "declares sizes that the files really have (the apple-touch icon is 180 by 180)" do
    expect(BrandIcons.png_size(File.join(copies, "apple-touch-icon.png"))).to eq("180x180")
    expect(BrandIcons.png_size(File.join(copies, "icon.png"))).to eq("512x512")
  end

  it "reports a name whose bytes differ and no other (AC-2.6)" do
    Dir.mktmpdir do |one|
      Dir.mktmpdir do |two|
        %w[a.png b.png].each do |name|
          File.binwrite(File.join(one, name), "bytes".b)
          File.binwrite(File.join(two, name), "bytes".b)
        end
        File.binwrite(File.join(two, "b.png"), "bytez".b)

        expect(differing.call(one, two, %w[a.png b.png])).to eq([ "b.png" ])
        expect(differing.call(one, two, %w[a.png c.png])).to eq([ "c.png" ])
      end
    end
  end
end
```

```ruby
# spec/requests/brand_files_spec.rb
require "rails_helper"
require_relative "../support/brand_icons"

# Spec 052 AC-1.3 and AC-2.5: every URL the head links is answered, and the seven files are served as the files they are.
RSpec.describe "The brand files, served", type: :request do
  brand = File.expand_path("../../public", __dir__)

  BrandIcons::NAMES.each do |name|
    it "serves /#{name} as an image with the file's own bytes (AC-2.5)" do
      get "/#{name}"

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to start_with("image/")
      expect(response.body.b).to eq(File.binread(File.join(brand, name)))
    end
  end

  it "answers 200 to every icon, apple-touch and manifest href of the layout's head (AC-1.3)" do
    get "/"
    hrefs = Nokogiri::HTML5(response.body).css("head link").filter_map { |link| link["href"] if link["rel"].match?(/icon|manifest/) }

    expect(hrefs.sort).to eq(%w[/apple-touch-icon.png /favicon.ico /icon.svg /manifest.json])
    hrefs.each do |href|
      get href
      expect(response).to have_http_status(:ok), href
    end
  end
end
```

Run `bundle exec rspec spec/assets/brand_icons_spec.rb spec/requests/brand_files_spec.rb`: red for the five missing files and the two that differ (the red circle).

### 2.2 Code (green)

```sh
cd web
for f in favicon.ico icon.svg icon.png icon-192.png icon-maskable-192.png icon-maskable-512.png apple-touch-icon.png; do cp ../assets/brand/rails/public/$f public/$f; done
```

Run both specs green, then show the byte spec able to fail: append a byte to `public/icon-192.png`, see AC-2.1 name it, then recopy it with `cp ../assets/brand/rails/public/icon-192.png public/`. Commit: "Add the brand icons to public".

**Verification:** `cmp` of each pair prints nothing; `git status` shows `icon.svg` and `icon.png` modified and five files untracked until they are added.

## Phase 3: The manifest (Story 3)

**Implements:** D4. **Satisfies:** AC-3.1 to AC-3.6.

### 3.1 Specs first (red)

Append to `spec/requests/manifest_spec.rb`, which also needs `require "json"` and the support module:

```ruby
require_relative "../support/brand_icons"

RSpec.describe "The manifest", type: :request do
  public_dir = File.expand_path("../../public", __dir__)
  brand = JSON.parse(File.read(File.expand_path("../../../assets/brand/rails/manifest-icons.json", __dir__)))
  tokens = File.read(File.expand_path("../../../assets/brand/tokens/colors.css", __dir__))
  let(:manifest) { get("/manifest.json") && JSON.parse(response.body) }

  it "carries the app's name, identity, start, scope, display and language (AC-3.1)" do
    expect(manifest).to include("name" => "Trucebearer", "short_name" => "Trucebearer", "id" => "/", "start_url" => "/",
                                "scope" => "/", "display" => "minimal-ui", "lang" => "en")
    expect(manifest["description"]).to eq("Enter your secret orders on your phone and have each turn adjudicated, around a physical board.")
    expect(response).to have_http_status(:ok)
  end

  it "lists the brand package's icons, entry for entry, all present in public/ (AC-3.2)" do
    expect(manifest["icons"]).to eq(brand["icons"])
    manifest["icons"].each { |icon| expect(File).to exist(File.join(public_dir, icon["src"])), icon["src"] }
  end

  it "declares the size each PNG really has (AC-3.3)" do
    manifest["icons"].each { |icon| expect(BrandIcons.png_size(File.join(public_dir, icon["src"]))).to eq(icon["sizes"]), icon["src"] }
  end

  it "uses the package's colors, the layout's theme-color and the Iron token, and no other (AC-3.4)" do
    iron = tokens[/--tb-iron:\s*(#\h{6})/, 1]
    get "/"
    theme = Nokogiri::HTML5(response.body).at_css("meta[name=theme-color]")["content"]

    expect([ manifest["theme_color"], manifest["background_color"], brand["theme_color"], brand["background_color"], theme ].map(&:downcase).uniq)
      .to eq([ iron.downcase ])
  end

  it "has no placeholder color and none of the fields D4 leaves out (AC-3.5)" do
    expect(manifest.values.grep(String)).not_to include("red")
    expect(manifest.keys & %w[orientation shortcuts screenshots related_applications]).to be_empty
  end

  it "sets no cookie and is the same with or without the game cookies (AC-3.6)" do
    get "/manifest.json"
    plain = [ response.status, response.body, response.headers["Set-Cookie"] ]
    cookies["host_abc"] = "1"
    cookies["seat_abc"] = "2"
    cookies["step_in_abc"] = "3"
    get "/manifest.json"

    expect(plain.last).to be_nil
    expect(response.headers["Set-Cookie"]).to be_nil
    expect([ response.status, response.body ]).to eq(plain.first(2))
  end
end
```

(The first `RSpec.describe` of Phase 1 and this one may share one file with a single `require`; the plan keeps them as two blocks.) Red: the template still has `red`, two icon entries and no `lang`, `id` or `short_name`.

### 3.2 Code (green)

`app/views/pwa/manifest.json.erb`:

```json
{
  "name": "Trucebearer",
  "short_name": "Trucebearer",
  "id": "/",
  "description": "Enter your secret orders on your phone and have each turn adjudicated, around a physical board.",
  "start_url": "/",
  "scope": "/",
  "display": "minimal-ui",
  "lang": "en",
  "theme_color": "#22262B",
  "background_color": "#22262B",
  "icons": [
    { "src": "/icon-192.png", "sizes": "192x192", "type": "image/png", "purpose": "any" },
    { "src": "/icon.png", "sizes": "512x512", "type": "image/png", "purpose": "any" },
    { "src": "/icon-maskable-192.png", "sizes": "192x192", "type": "image/png", "purpose": "maskable" },
    { "src": "/icon-maskable-512.png", "sizes": "512x512", "type": "image/png", "purpose": "maskable" }
  ]
}
```

Run `spec/requests/manifest_spec.rb spec/requests/order_secrecy_spec.rb spec/styles/words_spec.rb`. Commit: "Serve the web app manifest from the brand package's values".

**Verification:** the spec above; `curl -s localhost:3000/manifest.json | ruby -rjson -e 'JSON.parse(STDIN.read)'` exits 0 on a running dev server.

## Phase 4: The static error pages (Story 5)

**Implements:** D6. **Satisfies:** AC-5.1 to AC-5.3.

### 4.1 Specs first (red)

Append to `spec/requests/brand_head_spec.rb` (it needs no request, only the files):

```ruby
RSpec.describe "The static error pages (spec 052 Story 5)" do
  pages = %w[400.html 404.html 406-unsupported-browser.html 422.html 500.html]

  pages.each do |name|
    it "links the two favicons in #{name} and nothing else of the brand head (AC-5.1, AC-5.2)" do
      head = Nokogiri::HTML5(File.read(Rails.root.join("public", name))).at_css("head")
      links = BrandIcons.links(head)

      expect(links).to eq([ BrandIcons::ICO_LINK, BrandIcons::SVG_LINK ])
      expect(head.css("link[rel=manifest], link[rel=apple-touch-icon], meta[name=theme-color]")).to be_empty
      expect(head.at_css("style")).not_to be_nil
      expect(head.at_css("meta[name=robots]")).not_to be_nil
    end
  end
end
```

`require "rails_helper"` is already at the top of the file; this block does not use a request. Red: no links.

### 4.2 Code (green)

In each of the five files, add these two lines after the `robots` meta (line 11), at the same indentation:

```html
    <link rel="icon" href="/favicon.ico" sizes="16x16 32x32 48x48">
    <link rel="icon" href="/icon.svg" type="image/svg+xml">
```

Commit: "Link the favicon from the static error pages". **Verification:** the spec; `git diff --stat -- public/*.html` shows two insertions per file and no deletion (AC-5.3, a review check).

## Phase 5: The notice and the design-system section (Story 6)

**Implements:** D2, D8. **Satisfies:** AC-6.1, AC-6.2, AC-6.4.

### 5.1 Specs first (red)

```ruby
# spec/docs/brand_notice_spec.rb
require "spec_helper"
require_relative "../support/brand_icons"

# Spec 052 Story 6: the notice of the copies is kept in web/NOTICE, and the design system says where the icons come from.
RSpec.describe "The brand icons' notice and documentation" do
  web = File.expand_path("../..", __dir__)
  notice = File.read(File.join(web, "NOTICE")).gsub("(C)", "©").split.join(" ")
  doc = File.read(File.join(web, "docs/design-system.md"))

  it "names each copied file, its source, and CC BY-SA 4.0 with assets/LICENSE (AC-6.1)" do
    BrandIcons::NAMES.each { |name| expect(notice).to include(name) }
    expect(notice).to include("assets/brand/rails/public/")
    expect(notice).to include("apple-touch-icon.png) are unchanged copies of the files in assets/brand/rails/public/")
    expect(notice).to include("in the repository root, kept byte for byte, and are CC BY-SA 4.0 (see assets/LICENSE)")
    expect(notice).to include("The unit and supply-center drawings inlined by the app are copies") # the earlier sentences stay
  end

  it "keeps the design-system section on the brand icons and the manifest (AC-6.4)" do
    expect(doc).to include("## Brand icons and the manifest")
    section = doc[/## Brand icons and the manifest.*?(?=\n## |\z)/m]
    [ "assets/brand/rails/public/", "never edited", "#22262B", "minimal-ui", "spec/assets/brand_icons_spec.rb", "spec/requests/manifest_spec.rb" ].each do |text|
      expect(section).to include(text)
    end
  end
end
```

AC-6.2 is `spec/docs/license_map_spec.rb` run unchanged. Red: no sentence, no section.

### 5.2 Code (green)

`NOTICE`: the lines of the "Artwork" paragraph from "copies of the master artwork" to its end (lines 46 to 51 today) become the text below, re-wrapped at 74 columns or fewer; no blank line is added, and the paragraph "Fonts" and the last paragraph (which `NoticeText` reads) are untouched:

```
copies of the master artwork in the repository root, kept byte for byte in
app/assets/images/icons/, and are CC BY-SA 4.0 (see assets/LICENSE). The
seven brand icon files in public/ (favicon.ico, icon.svg, icon.png,
icon-192.png, icon-maskable-192.png, icon-maskable-512.png and
apple-touch-icon.png) are unchanged copies of the files in
assets/brand/rails/public/ in the repository root, kept byte for byte, and
are CC BY-SA 4.0 (see assets/LICENSE). The wordmark is set in Fraunces, an
SIL Open Font License 1.1 typeface by The Fraunces Project Authors,
outlined to vector shapes.
```

`docs/design-system.md`, a new last section (after "Component catalog", at the end of the file as merged):

```markdown
## Brand icons and the manifest

The favicon, the app icons and the apple-touch icon in `web/public/` are byte-for-byte copies of the files in `assets/brand/rails/public/` (CC BY-SA 4.0, `assets/LICENSE`). They are never edited here: change the master in `assets/brand/masters/`, render it again, copy the file over, and `spec/assets/brand_icons_spec.rb` fails until the copy matches. The manifest (`app/views/pwa/manifest.json.erb`) restates `assets/brand/rails/manifest-icons.json`, and `spec/requests/manifest_spec.rb` compares them.

The manifest's `theme_color` and `background_color`, and the layout's `theme-color` meta, are Iron `#22262B`, the brand package's value (`--tb-iron`). It is the same Iron as `--color-text`, used here as the tint of the browser's toolbar, not as part of a page. `display` is `minimal-ui`, not `standalone`: a seat is held by a cookie, and an iOS home-screen app keeps its cookies apart from Safari, so the home-screen icon must open an ordinary Safari tab. Revisit it when sign-in (#42) lands. The layout has no `apple-mobile-web-app-capable` meta for the same reason. There is no service worker.
```

Run `bundle exec rspec spec/docs`. Commit: "Record the brand icons' notice and where they come from".

**Verification:** `spec/docs` green, including `license_map_spec.rb` and `design_system_spec.rb` unchanged.

## Phase 6: The whole suite and the checks

**Satisfies:** AC-7.2, AC-7.3, and the review checks AC-5.3, AC-6.3.

1. `bundle exec rspec` (once; no other run at the same time). All green, and no spec weakened (`git diff main -- spec/` shows added lines and the one classification line only, apart from the new files).
2. `bundle exec rubocop` on the changed Ruby files.
3. `git diff --name-only main...HEAD` lists only `web/` paths; `git diff --name-only main -- app/views` lists exactly `app/views/layouts/application.html.erb` and `app/views/pwa/manifest.json.erb` (AC-7.2: no other view, and `/styleguide` gets nothing); `git diff --stat main -- app/assets/stylesheets` is empty; `wc -c app/assets/stylesheets/*.css` still 32,248.
4. Run the app (`bin/rails server`), `curl -sI` each of the seven files and `/manifest.json` for 200, `curl -s /` and read the head; open `/` and `/404.html`'s tab icon in a browser through the Orca browser and confirm the favicon is the mark (a screenshot is not kept in the repository).
5. Merge `main` when it moves; re-run the suite after the merge.
6. The pull request description carries: the root `NOTICE` wording of D2 for #130, the manual check for #71 (the iOS home-screen icon opens Safari and shows the player's saved games), and the Opus review's findings with how each was handled.

## Spec coverage

| Spec | Phase |
|---|---|
| D1, FR-1, Story 2, AC-1.3 | 2 |
| D3, AC-1.4, AC-3.7 | 1 |
| D4, FR-2, Story 3 | 3 |
| D5, FR-3, AC-1.1, 1.2, 1.5, 1.6, Story 4 | 1 |
| D6, Story 5 | 4 |
| D2, D8, FR-4, Story 6 | 5 |
| D7, FR-5 | 1 to 5 |
| D10, AC-7.1 | 1 |
| AC-3.5 (the description's words) | 3, by `spec/styles/words_spec.rb`, which scans `app/` |
| AC-6.2 | 5, by `spec/docs/license_map_spec.rb` run unchanged |
| AC-7.2, AC-7.3, review checks | 6 |

## Changes after the Opus review (plan 1.0.1)

No blocking finding. Applied: the Phase 1 verification greps only the layout; the sentence that invited editing the sweep is gone (AC-7.3); the routes edit names lines 73 to 75; the layout edit says which lines are meant; the Phase 2 restore step recopies instead of `git checkout`; the NOTICE edit gives the exact final text and wrap; the AC-6.1 test asserts the new sentence, not the old one; the design-system text no longer says the palette lacks Iron and names `manifest_spec.rb` for the icons comparison (a small departure from spec D7, which put it in the byte spec; FR-5 allows request specs); AC-7.2 has a command; the already-green specs name their scratch edits; AC-3.6 sets cookies through the session's jar; the coverage table names AC-3.5 and AC-6.2; the commit trailer follows the session's attribution.
