# Plan 215: Leave out the page's own header inside the native app

**Spec:** `spec.md` in this folder (Approved). **Goal:** a request whose user agent carries Hotwire Native's marker gets the page without `<header>`, and the home page gets one extra secondary button ("Sign in" or "Account"); a browser's page does not change by a byte. Both changes use `hotwire_native_app?` (turbo-rails); no route, CSS, JavaScript, helper or setting is added.

Run commands from `web/`. Never run two rspec runs at once. Every phase is test first: the spec is written, run and seen failing for the stated reason, then the change is made.

## Files

| File | Change |
|---|---|
| `app/views/layouts/application.html.erb` | wrap the `<header>` element, and only it, in `<% unless hotwire_native_app? %> … <% end %>` |
| `app/views/home/index.html.erb` | one `<% if hotwire_native_app? %>` block after "Join a game" and before the lost-seat partial |
| `spec/support/native_agents.rb` (new), `spec/rails_helper.rb` | the user agent strings as constants, and the one `require_relative` line for them |
| `spec/requests/native_header_spec.rb` (new) | AC-1.x, AC-2.1b, AC-2.2, AC-2.3, AC-2.4, AC-3.x, AC-4.x |
| `spec/system/native_header_screens_spec.rb` (new) | AC-5.1 |
| `spec/support/system.rb` | `with_user_agent` helper beside `with_viewport` |
| `spec/system/native_header_media_spec.rb` (new) | PR media, tagged `media: true` |
| `docs/design-system.md`, `docs/behavior/access.md`, `docs/behavior/games-and-joining.md`, `CHANGELOG.md` | AC-6.1, AC-6.2 |
| `docs/specs/215-native-header/` | deleted in the last commit before the pull request is ready |

Nothing in `config/routes.rb`, `app/helpers/` or `app/assets/` changes, so nothing collides with the navigation-rules endpoint work.

## Phase 0: capture the browser baseline (before any code changes)

**Satisfies** AC-2.1 (the "once" proof). The tree's `app/` is still identical to `main`, so the bodies captured now are what `main` serves.

A throwaway spec outside the repo (in the session scratchpad, never committed) writes the browser-agent bodies of `/` signed out, `/` signed in, `/join` and `/sign-in` to a directory given by `BODIES_DIR`:

```ruby
require "rails_helper"

RSpec.describe "capture", type: :request do
  let(:dir) { ENV.fetch("BODIES_DIR") }
  let(:chrome) { { "User-Agent" => "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36" } }

  it "writes the bodies" do
    FileUtils.mkdir_p(dir)
    { "home" => "/", "join" => "/join", "sign-in" => "/sign-in" }.each do |name, path|
      get path, headers: chrome
      File.write(File.join(dir, "#{name}.html"), response.body)
    end
    browser, = sign_in_session(make_account)
    browser.get "/", headers: chrome
    File.write(File.join(dir, "home-signed-in.html"), browser.response.body)
  end
end
```

Command: `BODIES_DIR=$SCRATCH/before bundle exec rspec $SCRATCH/capture_spec.rb`. Expected: 1 example, 0 failures, four files written. The same command with `BODIES_DIR=$SCRATCH/after` runs in Phase 5, then `diff -r $SCRATCH/before $SCRATCH/after` (asset digests are unchanged because no asset changes; if one differs, mask with `sed -E 's/-[0-9a-f]{8,}\./-DIGEST./g'` on both sides and say so). The command and its empty diff go in the pull request description.

## Phase 1: the header is left out for a native request

**Satisfies** FR-1, FR-4, AC-1.1 to AC-1.3, AC-2.2, AC-4.1, AC-4.2.

First `spec/support/native_agents.rb`, loaded by a `require_relative "support/native_agents"` line added to `spec/rails_helper.rb` beside the other support requires (that file lists them one by one):

```ruby
# The user agents the native shells send (the marker is the application name, so the iOS agent has no Version/ or Safari/ token).
module NativeAgents
  IOS = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_2 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Hotwire Native iOS; Turbo Native iOS; bridge-components: []"
  ANDROID = "Mozilla/5.0 (Linux; Android 14; Pixel 8 Build/AP2A.240805.005; wv) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/131.0.0.0 Mobile Safari/537.36 Hotwire Native Android; Turbo Native Android; bridge-components: []"
  LEGACY = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_2 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Turbo Native iOS"
  OLD_IOS = IOS.sub("17_2", "16_0")
  OLD_ANDROID = ANDROID.sub("Chrome/131", "Chrome/100")
  CHROME = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
  LOOKALIKE = "#{CHROME} Native Browser"
end
```

Failing spec first (`spec/requests/native_header_spec.rb`):

```ruby
require "rails_helper"

# A native shell's page has no header of its own: the native bar already shows the title and Back
# (docs/design-system.md, "The frame").
RSpec.describe "The native header", type: :request do
  def page = Nokogiri::HTML5(response.body)
  def native(agent) = { "User-Agent" => agent }

  [ [ "iOS", NativeAgents::IOS ], [ "Android", NativeAgents::ANDROID ], [ "legacy Turbo Native", NativeAgents::LEGACY ] ].each do |name, agent|
    it "leaves the header out for the #{name} shell and keeps the title, main and footer" do
      get "/", headers: native(agent)

      expect(response).to have_http_status(:ok)
      expect(page.css("body > header, .app-header, a.app-header__name, a.app-header__link")).to be_empty
      expect(page.at_css("title").text).to eq("Trucebearer")
      expect(page.css("main").size).to eq(1)
      expect(page.css("footer").size).to eq(1)
      expect(page.css("footer a").map { |a| a.text.strip }).to eq([ "About this instance" ])
    end
  end

  it "keeps a page's own title" do
    get "/about", headers: native(NativeAgents::IOS)
    expect(page.at_css("title").text).to eq(Nokogiri::HTML5(begin get("/about"); response.body end).at_css("title").text)
  end

  [ nil, NativeAgents::CHROME, NativeAgents::LOOKALIKE ].each do |agent|
    it "keeps the header for #{agent ? agent[-24..] : 'no user agent'}" do
      get "/", headers: agent ? native(agent) : { "User-Agent" => nil }

      expect(page.css("body > header.app-header").size).to eq(1)
      expect(page.at_css("header a.app-header__link").text.strip).to eq("Sign in")
    end
  end

  it "passes the browser check for a current shell and turns away one below the floor, as for a browser" do
    [ NativeAgents::IOS, NativeAgents::ANDROID, NativeAgents::LEGACY ].each do |agent|
      get "/", headers: native(agent)
      expect(response).to have_http_status(:ok)
    end
    [ NativeAgents::OLD_IOS, NativeAgents::OLD_ANDROID ].each do |agent|
      get "/", headers: native(agent)
      expect(response).to have_http_status(:not_acceptable)
    end
  end
end
```

Run `bundle exec rspec spec/requests/native_header_spec.rb`: expected failures are the native examples (a header is still drawn); the browser, lookalike and 406 examples already pass. Then change the layout:

```erb
  <body class="app">
    <% unless hotwire_native_app? %>
    <header class="app-header">
      <div class="app-column">
        … unchanged, same indentation …
      </div>
    </header>
    <% end %>

    <main class="app-main app-column">
```

The two tag lines contain only the ERB tag, so Erubi's trim removes each whole line and a browser's output is unchanged. Re-run: all pass. Run `bundle exec rspec spec/requests/layout_spec.rb spec/requests/header_link_spec.rb spec/requests/footer_spec.rb` to show the browser-variant specs still pass (AC-6.3).

Commit: "Leave the page's header out for a native request".

## Phase 2: the home page row

**Satisfies** FR-3, AC-3.1, AC-3.2, AC-2.1b, AC-2.3.

Add to `native_header_spec.rb` (failing first):

```ruby
  describe "the home page row" do
    def buttons = page.css("main a.button").map { |a| [ a.text.strip, a["href"], a["class"] ] }

    it "adds Sign in after Join a game for a signed-out shell, and leaves the lost-seat line last" do
      get "/", headers: native(NativeAgents::IOS)

      expect(buttons).to eq([
        [ "Sign in to host a game", "/sign-in", "button" ],
        [ "Join a game", "/join", "button button--secondary" ],
        [ "Sign in", "/sign-in", "button button--secondary" ]
      ])
      expect(page.css("main a.button, main p").last.text).to eq(page.css("main p").last.text) # the lost-seat note is still last
    end

    it "adds Account for a signed-in shell" do
      shell, = sign_in_session(make_account)
      shell.get "/", headers: native(NativeAgents::IOS)
      listed = Nokogiri::HTML5(shell.response.body).css("main a.button").map { |a| [ a.text.strip, a["href"], a["class"] ] }

      expect(listed).to eq([
        [ "Create a game", "/games/new", "button" ],
        [ "Join a game", "/join", "button button--secondary" ],
        [ "Account", "/account", "button button--secondary" ]
      ])
    end

    it "gives a browser only the first two buttons" do
      get "/", headers: native(NativeAgents::CHROME)
      expect(buttons.map(&:first)).to eq([ "Sign in to host a game", "Join a game" ])
    end

    it "is on no other page" do
      %w[/join /sign-in /about].each do |path|
        get path, headers: native(NativeAgents::IOS)
        expect(page.css("main a[href='/account'], main a.button--secondary[href='/sign-in']")).to be_empty, path
      end
    end
  end
```

Implementation, in `home/index.html.erb`, between the "Join a game" line and the lost-seat render, each ERB tag on its own line:

```erb
  <%= link_to "Join a game", join_path, class: "button button--secondary" %>
  <% if hotwire_native_app? %>
  <%= signed_in? ? link_to("Account", account_path, class: "button button--secondary") : link_to("Sign in", sign_in_path, class: "button button--secondary") %>
  <% end %>
  <%= render "shared/lost_seat" %>
```

Before writing "is on no other page", run `grep -n "sign_in_path\|account_path" app/views/sign_in_checks app/views/accounts` and drop a path from the list if it holds that link by design; use only `/join`, `/about` and `/` (with the row asserted to appear once) when in doubt.

Also in this phase, AC-2.1b and AC-2.3, in a second describe:

```ruby
  describe "native equals browser, minus the header and the home row" do
    def strip(html)
      doc = Nokogiri::HTML5(html)
      doc.css("body > header.app-header").each(&:remove)
      doc.css("main a.button--secondary[href='/account'], main a.button--secondary[href='/sign-in']").each(&:remove)
      doc.to_html.gsub(/\s+/, " ")
    end

    PATHS = %w[/ /join /sign-in /about].freeze

    it "differs only by the header element and the row, signed out" do
      PATHS.each do |path|
        get path, headers: native(NativeAgents::CHROME);  plain = response.body
        get path, headers: native(NativeAgents::IOS);     shell = response.body
        expect(strip(shell)).to eq(strip(plain)), path
      end
    end

    it "carries the same Cache-Control for both variants and never public" do
      PATHS.each do |path|
        get path, headers: native(NativeAgents::CHROME); plain = response.headers["Cache-Control"]
        get path, headers: native(NativeAgents::IOS);    shell = response.headers["Cache-Control"]
        expect(shell).to eq(plain)
        expect(shell).not_to include("public")
      end
    end

    it "gives each request its own variant in either order" do
      get "/", headers: native(NativeAgents::IOS);    expect(page.css("header.app-header")).to be_empty
      get "/", headers: native(NativeAgents::CHROME); expect(page.css("header.app-header").size).to eq(1)
      get "/", headers: native(NativeAgents::IOS);    expect(page.css("header.app-header")).to be_empty
    end
  end
```

The signed-in pages in the table (`/account`, the home page) are covered with a `sign_in_session` shell in a third example of the same shape. For the game pages the spec builds a started game with the helper the other request specs use (`grep -n "Game.start!" spec/requests/host_spec.rb` shows the call) and compares the seat page and the host page under the host's cookie, which `spec/support/game_flow.rb` documents.

Run `bundle exec rspec spec/requests/native_header_spec.rb`, then implement, then re-run: all pass. Run `bundle exec rspec spec/requests/home_games_spec.rb spec/requests/resume_game_spec.rb spec/requests/root_spec.rb spec/requests/home_claimed_seats_spec.rb` (the home page's other specs, all browser variant). Commit: "Add the Sign in and Account row to the native home page".

## Phase 3: the structural guard

**Satisfies** AC-2.4 and the flash and banner part of AC-4.1.

The check reads the layout source, so it passes only once Phase 1's change exists; it is written after Phase 1, and its power to fail is proved by a third example that applies the same expressions to strings:

```ruby
  describe "the layout source" do
    let(:source) { Rails.root.join("app/views/layouts/application.html.erb").read }

    it "has one native conditional, and it wraps only the header element" do
      expect(source.scan("hotwire_native_app?").size).to eq(1)

      block = source[/<%\s*unless hotwire_native_app\?\s*%>\n(.*?)<%\s*end\s*%>/m, 1]
      expect(block).to be_present
      expect(block.strip).to start_with('<header class="app-header">').and end_with("</header>")
      expect(block.scan("<header").size).to eq(1)
    end

    it "keeps the flash lines and the banner inside main, outside the conditional" do
      main = source[%r{<main.*?</main>}m]
      expect(main).to include("flash[:banner]", "flash[:notice]")
      expect(main).not_to include("hotwire_native_app?")
    end
  end
```

Add the guard's own proof to the same describe, with the check written as a lambda the two examples share:

```ruby
    it "would catch a second conditional or a wider block" do
      wider = "<% unless hotwire_native_app? %>\n<header class=\"app-header\"></header>\n<main></main>\n<% end %>\n<%= hotwire_native_app? %>"
      expect(wider.scan("hotwire_native_app?").size).to eq(2)
      block = wider[/<%\s*unless hotwire_native_app\?\s*%>\n(.*?)<%\s*end\s*%>/m, 1]
      expect(block.strip).not_to end_with("</header>")
    end
```

Run it: expected pass. Commit: "Guard that the layout's only native conditional wraps the header".

## Phase 4: geometry in a real browser

**Satisfies** AC-5.1, FR-4 (action area), and the Non-Functional geometry targets.

`spec/support/system.rb`, inside `ViewportHelper` beside `with_viewport`:

```ruby
  # Runs the block with the browser sending this user agent (a native shell's, for example). The override is cleared afterwards.
  # Give a Chrome 120 or later agent so the browser check lets the page through.
  def with_user_agent(agent)
    browser = page.driver.browser
    browser.execute_cdp("Emulation.setUserAgentOverride", userAgent: agent)
    yield
  ensure
    begin
      browser&.execute_cdp("Emulation.setUserAgentOverride", userAgent: "")
    rescue Selenium::WebDriver::Error::WebDriverError
      # The browser is gone; keep the original failure rather than hide it.
    end
  end
```

`spec/system/native_header_screens_spec.rb`:

```ruby
require "rails_helper"

# A native shell's pages at phone width: no header, nothing sideways, the home page's three buttons a full tap high, and the action
# area still at the bottom of a tall viewport (docs/design-system.md, "The frame").
RSpec.describe "Pages inside a native shell", type: :system do
  around { |example| with_passphrase { example.run } }

  [ 360, 390 ].each do |width|
    it "has no header, no sideways scroll and three tall buttons on the home page at #{width} pixels" do
      with_viewport(width, 800) do
        with_user_agent(NativeAgents::ANDROID) do
          visit "/"

          expect(page).to have_css("h1", text: "Trucebearer")
          expect(page).to have_no_css("header")
          widths = evaluate_script("({ scroll: document.documentElement.scrollWidth, client: document.documentElement.clientWidth })")
          expect(widths["scroll"]).to be <= widths["client"]
          sizes = evaluate_script("Array.from(document.querySelectorAll('main a.button')).map((a) => { const r = a.getBoundingClientRect(); return [r.width, r.height]; })")
          expect(sizes.size).to eq(3)
          sizes.each do |w, h|
            expect(h).to be >= 43.5
            expect(w).to be >= 43.5
          end
          # Only main's own top padding (--space-5) sits above the first content: no empty band where the header was.
          gap = evaluate_script("document.querySelector('main h1').getBoundingClientRect().top - document.querySelector('main').getBoundingClientRect().top")
          padding = evaluate_script("parseFloat(getComputedStyle(document.querySelector('main')).paddingTop)")
          expect(gap).to be_within(1).of(padding)
          expect(evaluate_script("document.querySelector('main').getBoundingClientRect().top")).to be_within(1).of(0)
        end
      end
    end
  end
end
```

(The Android agent is used because the override must carry Chrome 120 or later for `allow_browser`; it carries Chrome 131.) A second example checks the action area: it visits a seat's order screen, the page `about_screens_spec.rb` uses for its sticky bar (copy that spec's game setup), asserts `.app-actions` bottom equals `window.innerHeight` within half a pixel at 800 pixels high, and that no `header` exists.

Run `bundle exec rspec spec/system/native_header_screens_spec.rb`: the examples fail first on `have_no_css("header")` (before Phase 1's change the layout drew it; since Phase 1 is already done, the failure the implementer sees first is the missing `with_user_agent` helper, NoMethodError), then pass once the helper exists. Commit: "Check a native shell's pages at phone width".

## Phase 5: documents, changelog, media, proof and retirement

**Satisfies** AC-6.1, AC-6.2, the media requirement, AC-2.1.

1. `docs/design-system.md`, "The frame": rewrite the opening ("Every page has the same frame: a header …") to say a browser's page has the header and a native shell's does not, add the rule from the spec's "The rule the design system gets" section, and reword "never hides the header or action area (a native wrapper decides that)" to "never hides the header or action area with CSS: the layout leaves the header out for a native request, and the native bar shows the title". Amend "Accessibility" ("The layout owns the landmarks (`header`, `main`)") to name the landmarks per variant, the `.app-header` line in the catalog (a browser-only part), and manual check 4 (the header, content and action area keep clear of the unsafe edges: "in a browser" for the header).
2. `docs/behavior/access.md`, "Where sign-in is reached": the header link in a browser, the home page row in a native shell, and the home page's existing "Sign in to host a game" button; and the "apart from the header link" line at its "Guest play is untouched" bullet.
3. `docs/behavior/games-and-joining.md`: the "Create a game" line near line 68, the "No cards" line near 76 and the route table row for `/` near 99 say the native home page has one more button. Run `bundle exec rspec spec/docs` to prove every pointer still leads to a real heading.
4. `CHANGELOG.md`, under "Unreleased" / "Added" (first bullet): "Inside the native app the page has no header (#215). A request with Hotwire Native's user agent gets the page without its header, since the native bar already shows the title and Back, and the home page gets a "Sign in" or "Account" button under "Join a game". A browser's page is unchanged. No new setting." (Check `grep -n "^### " CHANGELOG.md | head` for the right sub-heading under Unreleased, and add after the newest entry's neighbors without touching any other entry, so a merge with other pull requests' entries keeps both.)
5. Media: `spec/system/native_header_media_spec.rb`, `media: true`, copied from `spec/system/pr_media_example_spec.rb`: inside `with_viewport(360, 640)`, screenshot `/` in a browser agent ("home-browser"), with `with_user_agent(NativeAgents::ANDROID)` ("home-native", signed out) and again signed in via `sign_in_browser` ("home-native-signed-in"), and the same for a game's seat page ("seat-browser", "seat-native"). `bin/pr-media --only spec/system/native_header_media_spec.rb <pull request number>` runs after the draft pull request exists.
6. Proof of AC-2.1: run the Phase 0 command into `$SCRATCH/after` and `diff -r`; record the command and the (empty) diff in the pull request description.
7. Retire the spec: `git rm -r docs/specs/215-native-header` in the last commit before `gh pr ready`, after folding what is lasting into the documents above. `bundle exec rspec spec/docs/retired_specs_spec.rb` passes. No code, test or system document cites the spec number or the Issue number of a follow-up (the follow-up Issue goes in the pull request description only).
8. Whole suite: `bundle exec rspec` (never two runs at once), then `bin/rubocop` if the project runs it in CI (`grep -n rubocop ../.github/workflows/web.yml`).

## Commands that prove each "Done when" item

| Item | Command | Expected |
|---|---|---|
| A native request gets no header; a browser's page unchanged | `bundle exec rspec spec/requests/native_header_spec.rb` plus the Phase 0 diff | all green; diff empty |
| Sign in and Account reachable | the "home page row" describe in the same file; `spec/system/native_header_screens_spec.rb` | green |
| The frame states the rule | `grep -n "Hotwire Native" docs/design-system.md` and `bundle exec rspec spec/docs` | the rule is in "The frame"; docs specs green |
| Unreleased entry | `grep -n "#215" CHANGELOG.md` | one entry |
| Spec retired | `bundle exec rspec spec/docs/retired_specs_spec.rb` | green, folder gone |
| Whole app | `bundle exec rspec` | 0 failures |

## Self-review

FR-1 and FR-4 are Phase 1; FR-3 Phase 2; FR-2 Phases 0, 2 and 3; FR-5 holds by design (the static pages and 406 page do not use the layout; asserted by the 406 example); FR-6 holds with no change (the style guide keeps its `div.app-header` sample; Phase 1's `body > header` selectors do not match it); FR-7 holds because no file outside the table changes. D4 (caching) is asserted by the Cache-Control and either-order examples; the stream and fragment claims are reasoning about code that this change does not touch.
