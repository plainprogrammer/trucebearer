# Plan 216: Serve the navigation rules to the native app

Implements `spec.md` (Approved, commit 16a20ab). Test first throughout: each phase writes its specs, sees them fail for the right reason, then makes them pass. Never two test runs at once.

## Goal

`GET /native/path-configuration/v1.json` answers the shell's rules with no session; a table-and-checker in `spec/` keeps the rules in step with the routes.

## Files

Create:
- `config/native/path-configuration.v1.json`: the rules, copied from `mobile/path-configuration.json` at commit fd38d3b8d232df1b573a87f4b379d9fcc13649a9 of the local branch `mobile/213-ios-shell` (read with `git show`, never from the working tree, never at run time).
- `app/controllers/native_path_configurations_controller.rb`: reads the file once when the class loads; one `show` action. Inherits `ActionController::Base` (as `Rails::PwaController` does), not `ApplicationController`.
- `spec/requests/native_path_configuration_spec.rb`: AC-1.x, 2.x, 4.x, 5.1.
- `spec/support/native_pages.rb`: the classification table (`PAGES`), the path builder, the resolver and the checker `problems(pages:, rules:, table: PAGES)`.
- `spec/requests/native_rules_routes_spec.rb`: AC-3.x, and the checker's test of itself.
- `docs/behavior/native-shells.md`: the lasting rules (folded from the spec).

Change:
- `config/routes.rb`: one route.
- `spec/docs/doc_pointers_spec.rb`: add `native-shells` to its `behavior_docs` list (it skips any other name, so a wrong heading in the new document would pass silently; the list also requires the document to start with `# `).
- `spec/support/secrecy_routes.rb`: one entry, `shows: :none`, with a sweep path.
- `docs/README.md` (index row), `docs/behavior/secrecy.md` ("No game data" list), `AGENTS.md` ("Ready for Hotwire Native", one bullet), `CHANGELOG.md` ("Unreleased" > "Added").

Delete at the end, before ready: `docs/specs/216-serve-navigation-rules/` (spec and plan). `spec/docs/retired_specs_spec.rb` then passes, and no file cites the spec.

Not touched: anything under `mobile/` or `../docs/`; `ApplicationController`; `config/environments/*`; `public/`.

## Phase 1: The endpoint (AC-1.x, 2.1-2.4, 4.x, 5.1; FR-1, FR-4)

**Test first** (`spec/requests/native_path_configuration_spec.rb`), run red (no route, 404):

```ruby
require "rails_helper"

RSpec.describe "The native path configuration", type: :request do
  let(:address) { "/native/path-configuration/v1.json" }
  let(:document) { JSON.parse(response.body) }

  it "answers 200 JSON to a request with no cookie and no particular user agent" do
    get address, headers: { "User-Agent" => "" }
    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("application/json")
    expect(document.keys).to include("settings", "rules")
  end

  it "answers a host, a seat holder, a stale cookie and a stranger the same bytes and sets no cookie" do
    # create_game / open_session as in manifest_spec; a forged account_session cookie is a fourth viewer
    ...answers.uniq.size == 1; every Set-Cookie nil; the forged cookie is not deleted (no Set-Cookie at all)
  end

  it "is not a redirect and never mentions sign-in"  # status 200, body has no "sign-in"
  it "is not turned away for a user agent allow_browser blocks"  # "Mozilla/5.0 ... Chrome/50"
  it "answers only at the one address" # v1.html, /native/path-configuration/v1, v2.json, /path-configuration.json, POST: 404; Accept: text/html still JSON
  it "has the format's shape" # settings Hash; rules non-empty; each rule patterns non-empty strings, properties Hash
  it "starts with the catch-all and carries the start-page rule" # rules.first patterns == [".*"], context default; some rule patterns == ["^/$"] with presentation replace_root
  it "uses only regexp syntax both platforms read the same way" # no /\(\?[^:]/ in any pattern; every pattern compiles
  it "gives a browser holding a live Rails session cookie and a pending flash the stranger's ETag and no Set-Cookie" # visit a page first (csrf token in the session), set a flash, then request the address
  it "sends Cache-Control public max-age=300 and no no-store, private, and no Vary: Cookie"
  it "answers a matching If-None-Match with 304 and no body, and an old tag with 200"
  it "changes the ETag when the document changes" # stub_const("NativePathConfigurationsController::BODY", other_json)
  it "answers HEAD with 200 and no body"
  it "leaves / and /up as they were and names the address nowhere else in app/ or config/" # grep of app/ and config/ outside routes.rb and the controller
  it "reads nothing under mobile/ and points at nothing there" # scans the controller, the JSON file, routes.rb, native_pages.rb and the behavior document for a "mobile" + "/" needle built from fragments, as retired_specs_spec builds its own; this spec file is not scanned
end
```

Boot read (the answer to "fail loudly on a missing file"): the controller's class body runs `BODY = load_document(FILE)`. Production has `eager_load = true`, so a missing or malformed file stops the app at boot; the suite loads the class on its first request, so it fails the suite. `load_document(file)` is a public class method so the three failure cases are tested without a production request:

```ruby
describe ".load_document" do
  it "returns the file's JSON, frozen"               # a tmp file with {"settings":{},"rules":[]}
  it "raises Errno::ENOENT for a missing file"       # tmp path that does not exist
  it "raises JSON::ParserError for malformed JSON"
  it "raises ArgumentError unless it is an object with a rules list"  # [] and {"rules": 1}
end
```

**Implement:**

```ruby
# app/controllers/native_path_configurations_controller.rb
# The navigation rules for the native shell: one JSON file, the same for everyone. It does not inherit ApplicationController, so it
# blocks no browser, reads no cookie and sets none (docs/behavior/native-shells.md, "The served rules").
class NativePathConfigurationsController < ActionController::Base
  FILE = Rails.root.join("config/native/path-configuration.v1.json")

  # Read once, when the class loads: a missing or malformed file stops a production boot (eager_load) and fails the suite.
  def self.load_document(file)
    body = file.read
    document = JSON.parse(body)
    raise ArgumentError, "#{file} is not a path configuration: an object with a rules list" unless document.is_a?(Hash) && document["rules"].is_a?(Array)

    body.freeze
  end

  BODY = load_document(FILE)

  # No `fresh_when`: its etaggers read the flash, which loads the session and can send Set-Cookie on a response marked public.
  def show
    expires_in 5.minutes, public: true
    response.weak_etag = BODY
    request.fresh?(response) ? head(:not_modified) : render(json: BODY)
  end
end
```

(`response.weak_etag=` and `request.fresh?` read no flash and no session. The spec proves it with a browser that holds a live Rails session cookie and a pending flash: it gets the same ETag as a stranger and no `Set-Cookie`. Strict freshness is on (`load_defaults 8.1`), so only `If-None-Match` decides the 304.)

Route, beside the manifest's, with a literal `.json` and no format suffix as the manifest has:

```ruby
# The navigation rules the native shell may fetch: versioned by the shape it reads (docs/behavior/native-shells.md, "The address").
get "native/path-configuration/v1.json" => "native_path_configurations#show", as: :native_path_configuration_v1, defaults: { format: :json }, format: false
```

The JSON file is `git show mobile/213-ios-shell:mobile/path-configuration.json` byte for byte (no comment, no name that echoes the game).

`spec/support/secrecy_routes.rb` gains `"GET /native/path-configuration/v1.json" => { shows: :none, revealed: :none, sweep: ->(_c) { "/native/path-configuration/v1.json" }, why: "..." }`.

**Prove:** `bundle exec rspec spec/requests/native_path_configuration_spec.rb spec/requests/order_secrecy_spec.rb spec/requests/manifest_spec.rb spec/docs` green (`spec/docs` scans the new spec files for AC, D and FR numbers, and `D6`-like words must not appear in them). Commit: "Serve the navigation rules at a versioned address".

## Phase 2: The rules cannot drift from the routes (AC-3.x; FR-3)

**Test first**, `spec/requests/native_rules_routes_spec.rb` and `spec/support/native_pages.rb` (the checker lives in `spec/` only). The checker is written first with its own tests on fake pages and rules, run red (no `NativePages`), then the real table is checked.

```ruby
# spec/support/native_pages.rb
module NativePages
  Page = Struct.new(:key, :path, keyword_init: true)   # key is SecrecyRoutes.key_for; path is a concrete path

  # kinds: :sheet, :push, :start, :not_a_page
  # Every GET route of the app (39 today and the new one). Anything not :sheet, :start or :not_a_page is a push, and is written out
  # so a new route has to be added here.
  PAGES = {
    "GET /" => :start,
    "GET /up" => :not_a_page, "GET /manifest.json" => :not_a_page, "GET /styleguide" => :not_a_page,
    "GET /native/path-configuration/v1.json" => :not_a_page,
    "GET /games/new" => :sheet,
    "GET /games/:public_id/host/close" => :sheet,
    "GET /games/:public_id/host/phases/:number/reveal" => :sheet,
    "GET /games/:public_id/host/phases/:number/reopen" => :sheet,
    "GET /games/:public_id/host/phases/:number/draw" => :sheet,
    "GET /games/:public_id/host/seats/:power/phases/:number/step-in" => :sheet,
    "GET /games/:public_id/host/seats/:power/reissue" => :sheet,
    "GET /games/:public_id/phases/:number/orders/:province" => :sheet,
    "GET /games/:public_id/host/seats/:power/phases/:number/orders/:province" => :sheet,
    "GET /games/:public_id/host/phases/:number/position/units/new" => :sheet,
    "GET /account/passkeys/new" => :sheet,
    "GET /account/passkeys/:id/remove" => :sheet,
    "GET /account/seats/:public_id/release" => :sheet,
    # pushes
    "GET /about" => :push, "GET /join" => :push, "GET /join/:code" => :push, "GET /sign-in" => :push, "GET /sign-in/check" => :push,
    "GET /sign-in/link" => :push, "GET /account" => :push,
    "GET /games/:public_id" => :push, "GET /games/:public_id/host" => :push, "GET /games/:public_id/history" => :push,
    "GET /games/:public_id/host-link" => :push, "GET /games/:public_id/seat-link" => :push,
    "GET /games/:public_id/host/seats/:power/qr" => :push,
    "GET /games/:public_id/host/seats/:power/phases/:number/orders" => :push,
    "GET /games/:public_id/phases/:number/orders" => :push,
    "GET /games/:public_id/phases/:number/results" => :push, "GET /games/:public_id/host/phases/:number/results" => :push,
    "GET /games/:public_id/phases/:number/replaced/:reopening" => :push,
    "GET /games/:public_id/host/phases/:number/position" => :push,
    "GET /games/:public_id/host/phases/:number/position/units/:province" => :push,
    "GET /games/:public_id/host/phases/:number/position/owners" => :push,
    "GET /games/:public_id/host/phases/:number/position/date" => :push
  }.freeze

  def self.app_pages(router = Rails.application.routes)   # GET routes minus SecrecyRoutes::FRAMEWORK; verb-less mounts skipped
  def self.sample_path(route, router)   # spec string with optional groups dropped, :seg and *glob -> "1"; raises "cannot build a sample path for route X: give it its own sample in NativePages" unless recognize_path gives the route's controller and action and a value for every one of the route's required parts (seat_orders#show and order_pickers#show each serve two routes, so the action alone is a weak check)
  def self.resolve(rules, target)       # every rule with a matching pattern, in order; later properties replace earlier; target = path + query
  def self.kind_of(properties)          # modal -> :sheet; replace_root -> :start; else :push
  def self.expand(pattern)              # (a|b|c) of plain words -> one pattern each, recursively
  def self.problems(pages:, rules:, table: PAGES)  # array of messages: unclassified page; table entry with no page; pattern (variant) matching no page; page resolving to another kind (bare, trailing slash, query)
end
```

The route spec (AC-3.1-3.8) asserts `NativePages.problems(pages: NativePages.app_pages, rules: served rules)` is empty, and has the test of the test: on fake pages and rules it must report each of a renamed route (a pattern matching nothing), a sheet with no rule, a push with a leftover sheet rule, an unclassified route (message names the route and says "classify it in spec/support/native_pages.rb"), a table entry with no route, a dead alternative, a sheet pattern looser than its page (matches a push page), and a route whose sample path cannot be recognised. It also asserts `/` is checked bare only (the `^/$` rule), and that the framework routes and the cable mount are not pages.

**Prove:** `bundle exec rspec spec/requests/native_rules_routes_spec.rb` green; then a throwaway mutation run (not committed), each making the suite red with a clear message: rename `host/close` to `host/finish` in `config/routes.rb`; add `get "games/:public_id/host/archive"` with no table entry; change the table entry of `reveal` to `:push`; delete a pattern from the JSON. Run them one after another, never in parallel, undo each with `git checkout -- <file>` before the next, and report the four failure messages in the pull request. Commit: "Keep the served navigation rules in step with the routes".

## Phase 3: Documents, changelog, and the fold (FR-5)

- `docs/behavior/native-shells.md`: "The address", "The version", "The served rules" (complete document, the three properties' meanings, replace not merge), "Caching", "An instance without it", "Keeping the rules in step with the routes" (the table, what the checks catch, and the one thing they do not: a modal-style page classified as a push), each a present-tense fact with its reason. No spec number, no pointer into `mobile/`.
- `docs/README.md` index row; `docs/behavior/secrecy.md` "No game data" list gains the path; `AGENTS.md` bullet: "A new page that is a single form or confirmation needs a rule in `config/native/path-configuration.v1.json` and an entry in `spec/support/native_pages.rb`; the suite fails without them."
- Code comments point at `(docs/behavior/native-shells.md, "The served rules")`, a heading `spec/docs/doc_pointers_spec.rb` checks.
- `CHANGELOG.md` "Unreleased" > "Added": the endpoint, its version, its caching, the table; "No visible change in a browser"; no setting.
- Delete `docs/specs/216-serve-navigation-rules/`.

**Prove:** `bundle exec rspec spec/docs` green (pointers, retired specs); `bin/rubocop` clean; whole `bundle exec rspec` green (system specs included); `bin/rails server` in development and `curl -i http://localhost:3000/native/path-configuration/v1.json` for the PR description (headers and body), plus a second `curl -i -H 'If-None-Match: <etag>'` showing 304.

## Done-when map (Issue 216)

| Done when | Proof |
|---|---|
| Served as JSON at a stable, versioned address, no session | Phase 1 spec; `curl` in the PR |
| A spec keeps the served rules in step with the routes | Phase 2 spec and the four mutation failures |
| A `mobile` Issue is opened | #222 (and #221 for the root documents), opened after Gate A |
| `CHANGELOG.md` "Unreleased" entry | Phase 3 |

## Risks and how the plan handles them

- Drift of the JSON from the shell's file before #213 merges: copy from fd38d3b; re-check `git diff fd38d3b mobile/213-ios-shell -- mobile/path-configuration.json` just before marking ready and report any drift.
- A GET route added by #215: the suite fails until the table has the line; the failure message says where. Whoever merges second adds it.
- ETag and the session: `fresh_when` is avoided because `ActionController::Base`'s flash etagger would load the session (Opus review); the explicit `weak_etag` form is covered by the session-cookie and pending-flash test.

## Note on AC-4.3

The spec's parenthetical says the test "calls the one function that makes the tag". The plan meets the criterion's Given/When/Then by stubbing the body constant (`stub_const`) and requesting again; the tag comes from `response.weak_etag=`, with no function of its own. The parenthetical is a how, not a requirement, and is not carried into the behavior document.
