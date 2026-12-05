# Implementation Plan: Session forms through Turbo

**Spec:** web/docs/specs/229-session-forms-through-turbo/spec.md
**Decisions:** recorded in web/docs/specs/229-session-forms-through-turbo/prd.md, "Architecture Decisions" (no ADR file)
**Created:** 2026-12-04
**Status:** Approved

All paths below are relative to `web/`. Run every command from `web/`.

## Global Constraints

- Every client gets the same markup and the same behavior; nothing is chosen by user agent.
- No controller's response changes. No change to the navigation rules or to `mobile/`.
- The trigger is "the form's own request was redirected", whatever status the landing page answers.
- The old connection is ended in whatever state it is in: open, still connecting, or waiting to reopen.
- The connection is ended before the redirected page's stream elements subscribe.
- A document that has opened no connection is left without one.
- Passkey sign-in keeps `location.replace`; the Dismiss button keeps `data-turbo="false"`.
- No new dependency and no new import-map pin (`spec/requests/order_pickers_spec.rb` pins the list of packages).
- A code comment or test description gives the reason itself or points at a document and heading. It never cites a spec number and never says what an earlier version did.
- Test first, with RSpec. System specs run headless Chrome.

Pre-implementation gates: all pass. One component is added (a listener of about ten lines in `app/javascript/application.js`), it uses Turbo's and Action Cable's own objects with no wrapper, and the markup contract (Phase 0) is written before any implementation.

---

## Goal

The typed-code form, the link-confirmation form and "Sign out" are Turbo forms for every client, and a document that signs in or out through one of them makes its next cable subscription on a socket identified with the new cookie.

---

## The design in one place

**The mark.** Each of the three forms carries `data-session-change="true"` and no `data-turbo`.

**The listener**, in `app/javascript/application.js`:

```js
// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
import { cable } from "@hotwired/turbo-rails"
import "controllers"

// Mobile Safari applies :active on touch only when the page has a touchstart listener. This one does nothing and is passive, so it never delays scrolling.
document.addEventListener("touchstart", () => {}, { passive: true })

// A form that starts or ends an account session ends this document's cable connection when its own request is redirected, which is
// when the session changed. The next stream element to subscribe opens a new socket, made with the new cookie
// (docs/behavior/live-updates.md, "The host-flag stream"). disconnect() stops the reconnecting and closes an open socket; a socket that is
// still connecting carries the old cookie too and disconnect() leaves it alone, so it is closed by hand.
document.addEventListener("turbo:submit-end", async (event) => {
  if (!event.target.matches("form[data-session-change]") || !event.detail.fetchResponse?.redirected) return

  const consumer = await cable.getConsumer()
  consumer.disconnect()
  consumer.connection.webSocket?.close()
})
```

Why each line is as it is (checked in the bundled `turbo.js`, turbo-rails 2.0.23):

- **`import { cable } from "@hotwired/turbo-rails"`** replaces the bare `import "@hotwired/turbo-rails"`: it loads the same module, so Turbo still starts.
- **In `application.js`, not a Stimulus controller.** The listener is registered in the same task that starts Turbo, so there is no moment when Turbo sends a form and the listener is not there. A controller is loaded by a later dynamic import. It also needs no new pin.
- **`fetchResponse?.redirected`** is true when the form's request was redirected (line 481). A 422 or a 429 from the form's own controller is not a redirect. A request with no answer has no `fetchResponse`.
- **`turbo:submit-end`** is dispatched synchronously when the request finishes (line 1046), and the page it lands on renders only after awaiting the response body and a frame, so the two `await`-free calls after `getConsumer()` (a few microtasks) run first.
- **`consumer.disconnect()`** stops the monitor and closes the socket if it is open (lines 5698-5707, 6003).
- **`webSocket?.close()`** closes a socket that is still connecting. After it, `isActive()` is false, so the next subscription's `ensureActiveConnection()` calls `open()`, which makes a new socket and starts the monitor again (lines 5683-5697, 6008).
- **No socket yet:** `getConsumer()` makes a consumer object and opens nothing; `disconnect()` and `?.close()` then do nothing.

**One residue, documented and accepted:** a reopen that Action Cable had already scheduled when the session changes (its half-second wait after a close, or its 200 ms wait after the page becomes visible) cannot be cancelled. It opens a socket by itself, after the cookie changed, so its identity is right. It can open on a page that draws no stream.

**Tests.** No JavaScript test runner exists in `web/` and none is added: the listener is exercised through the pages in system specs. Story 2's criteria pass today because of the full load, so Phase 1 removes the opt-out first and Phase 2's specs are seen to fail before the listener is written.

---

## Before Phase 0: commit the working documents

- [ ] Commit `docs/specs/229-session-forms-through-turbo/` (`prd.md`, `spec.md`, `plan.md`) on the branch `web/229-session-forms-through-turbo`: `Add the spec and plan for sending the session forms through Turbo (#229)`. Phase 5 removes the folder again.

---

## Phase 0: The markup contract and shared stream helpers

**Implements:** FR-1 | **Satisfies:** AC-1.1, AC-1.2, AC-1.3, AC-1.8, AC-3.2 (markup half), AC-3.3, AC-3.4
**Files:** `spec/requests/session_forms_spec.rb` (renamed from `spec/requests/session_full_load_spec.rb`), `spec/support/cable_streams.rb` (new), `spec/rails_helper.rb`, `spec/system/host_flags_live_spec.rb`
**Interfaces:** Consumes: nothing. Produces: the `CableStreams` module (`connected(count)`, `mark_document`, `same_document?`, `stream_name(channel)`, `host_flag_name`, `inject_source(channel, name, id)`, `inject_host_flag_source(name)`, `remember_socket`, `socket_state`, `turbo_visit(path)`), used by Phases 1 to 3; and the attribute name `data-session-change`.

Locks down what the three pages must draw before any view changes, and moves the stream helpers that the new system spec shares with `host_flags_live_spec.rb` into one module.

- [ ] Rename the request spec: `git mv spec/requests/session_full_load_spec.rb spec/requests/session_forms_spec.rb`
- [ ] Replace its contents:

  ```ruby
  require "rails_helper"
  require_relative "../support/results_fixtures"

  # A socket keeps the account it was identified with at its handshake, and Turbo Drive keeps one socket across visits. The three forms that start
  # or end an account session are Turbo forms marked data-session-change, and the page's script ends the document's socket when one of them is
  # redirected; the passkey sign-in ends in a full page load instead. The host page's Dismiss button leaves its document so that its own broadcast
  # does not refresh the page it redirects to (docs/behavior/live-updates.md, "The host-flag stream").
  RSpec.describe "Session forms, and where a full page load remains", type: :request do
    include ResultsFixtures

    def form_with_action(body, action_end) = Nokogiri::HTML5(body).css("form").find { |form| form["action"].to_s.end_with?(action_end) }

    def opted_out?(form) = form["data-turbo"] == "false"

    def session_change?(form) = form["data-session-change"] == "true"

    def mailed_token = Rack::Utils.parse_query(URI(ActionMailer::Base.deliveries.last.text_part.body.to_s[%r{/sign-in/link\?\S+}]).query)["token"]

    it "sends the typed-code form and the emailed-link form through Turbo, marked as session changes" do
      with_mail_on do
        post "/sign-in/email", params: { email: "ann@example.org" }
        get "/sign-in/check"
        code_form = form_with_action(response.body, "/sign-in/code")
        expect(opted_out?(code_form)).to be(false)
        expect(session_change?(code_form)).to be(true)

        get "/sign-in/link", params: { token: mailed_token }
        link_form = form_with_action(response.body, "/sign-in/link")
        expect(opted_out?(link_form)).to be(false)
        expect(session_change?(link_form)).to be(true)
      end
    end

    it "sends the sign-out button through Turbo, marked as a session change, and leaves 'Sign out of other devices' unmarked" do
      account = make_account(email: "ann@example.org")
      session, = sign_in_session(account)
      session.get "/account"

      sign_out = form_with_action(session.response.body, "/session")
      others = form_with_action(session.response.body, "/session/others")
      expect(opted_out?(sign_out)).to be(false)
      expect(session_change?(sign_out)).to be(true)
      expect(opted_out?(others)).to be(false)
      expect(session_change?(others)).to be(false)
    end

    it "draws the three forms the same for a native shell and a browser" do
      with_mail_on do
        post "/sign-in/email", params: { email: "ann@example.org" }
        token = mailed_token
        drawn = [ NativeAgents::IOS, NativeAgents::ANDROID, NativeAgents::CHROME ].map do |agent|
          get "/sign-in/check", headers: { "User-Agent" => agent }
          code = form_with_action(response.body, "/sign-in/code").to_html
          get "/sign-in/link", params: { token: token }, headers: { "User-Agent" => agent }
          [ code, form_with_action(response.body, "/sign-in/link").to_html ]
        end
        expect(drawn.uniq.size).to eq(1)
      end

      session, = sign_in_session(make_account(email: "host@example.org"))
      drawn = [ NativeAgents::IOS, NativeAgents::ANDROID, NativeAgents::CHROME ].map do |agent|
        session.get "/account", headers: { "User-Agent" => agent }
        form_with_action(session.response.body, "/session").to_html
      end
      expect(drawn.uniq.size).to eq(1)
    end

    it "gives the host page's Dismiss button data-turbo=false" do
      created = with_passphrase { create_game(power: "england") }
      france = created.game.take_seat!("france").first
      flag = created.game.flag_board!(france, 1, nil)
      created.session.get "/games/#{created.game.public_id}/host"

      form = form_with_action(created.session.response.body, "/board-flags/#{flag.id}/dismiss")
      expect(form).to be_present
      expect(opted_out?(form)).to be(true)
      expect(session_change?(form)).to be(false)
    end

    it "makes the passkey sign-in navigate with location, and leaves registering on Turbo" do
      source = Rails.root.join("app/javascript/controllers/passkey_controller.js").read
      navigation = source[/const result = await this\.post\(this\.urlValue.*?\n\s*\} catch/m]

      expect(navigation).to match(/this\.kindValue === "register"\s*\?\s*Turbo\.visit\(result\.redirect, \{ action: "replace" \}\)\s*:\s*location\.replace\(result\.redirect\)|if \(this\.kindValue === "register"\) \{?\s*Turbo\.visit\(result\.redirect, \{ action: "replace" \}\)/m)
      expect(navigation).to include("location.replace(result.redirect)")
    end
  end
  ```

- [ ] Run: `bundle exec rspec spec/requests/session_forms_spec.rb` — expect: the first two examples FAIL (the forms still carry `data-turbo="false"` and no mark); the other three PASS.
- [ ] Create `spec/support/cable_streams.rb`:

  ```ruby
  # What system specs use to watch a page's cable stream elements and its Action Cable connection. The consumer is reached through the module
  # turbo-rails exports, as the page's own script reaches it.
  module CableStreams
    def connected(count) = expect(page).to have_css("turbo-cable-stream-source[connected]", count: count, visible: :all, wait: 5)

    # A marker on the window shows later that the document was never reloaded.
    def mark_document = execute_script("window.sameDocument = true")

    def same_document? = evaluate_script("window.sameDocument === true")

    def stream_name(channel) = find("turbo-cable-stream-source[channel='#{channel}']", visible: :all)["signed-stream-name"]

    def host_flag_name = stream_name("HostFlagsChannel")

    # Puts a stream element into the page, as a browser that copied a name from another screen would.
    def inject_source(channel, name, id)
      execute_script(<<~JS, channel, name, id)
        const source = document.createElement("turbo-cable-stream-source")
        source.setAttribute("channel", arguments[0])
        source.setAttribute("signed-stream-name", arguments[1])
        source.id = arguments[2]
        document.body.appendChild(source)
      JS
    end

    def inject_host_flag_source(name) = inject_source("HostFlagsChannel", name, "injected-host-flags")

    # Keeps the document's present web socket on the window, so a later check can say whether it is still the one in use.
    def remember_socket
      page.evaluate_async_script(<<~JS)
        const done = arguments[arguments.length - 1]
        import("@hotwired/turbo-rails").then(({ cable }) => cable.getConsumer()).then((consumer) => {
          window.oldSocket = consumer.connection.webSocket
          done(true)
        })
      JS
    end

    # What the document's connection looks like now: whether it has a socket at all, whether that is the remembered one, the remembered
    # one's readyState (1 is open, 2 closing, 3 closed), and whether the connection reconnects by itself.
    def socket_state
      page.evaluate_async_script(<<~JS)
        const done = arguments[arguments.length - 1]
        import("@hotwired/turbo-rails").then(({ cable }) => cable.getConsumer()).then((consumer) => {
          const socket = consumer.connection.webSocket
          done({
            "present": socket != null,
            "same": socket != null && socket === window.oldSocket,
            "old_ready_state": window.oldSocket ? window.oldSocket.readyState : null,
            "monitor_running": !!consumer.connection.monitor.isRunning()
          })
        })
      JS
    end

    # A Turbo visit made by the page itself, as a shell's deep link or a tapped link would arrive: the document and its socket stay.
    def turbo_visit(path) = execute_script("Turbo.visit(arguments[0])", path)
  end
  ```

- [ ] Require it in `spec/rails_helper.rb`, after the line `require_relative "support/sign_in_browser"`:

  ```ruby
  require_relative "support/cable_streams"
  ```

- [ ] In `spec/system/host_flags_live_spec.rb`, add `include CableStreams` as the first line inside `RSpec.describe "Board flags on the host page, live", type: :system do`, and delete that block's own definitions of `connected`, `same_document?`, `host_flag_name` and `inject_host_flag_source` (the module's are the same). Leave `open_host_page`, `france_flags`, `socket`, `count_renders` and `renders` as they are.
- [ ] Run: `bundle exec rspec spec/system/host_flags_live_spec.rb` — expect: PASS (nothing about the app changed).
- [ ] Commit: `Pin the session forms' markup and share the stream helpers (#229)`

---

## Phase 1: The three forms go through Turbo

**Implements:** FR-1, FR-4 | **Satisfies:** AC-1.1 to AC-1.8, AC-3.1
**Files:** `app/views/sign_in_checks/show.html.erb`, `app/views/sign_in_links/show.html.erb`, `app/views/accounts/show.html.erb`, `spec/system/session_forms_spec.rb` (new)
**Interfaces:** Consumes: `CableStreams` (`mark_document`, `same_document?`, `turbo_visit`, `connected`). Produces: forms marked `data-session-change="true"`, which Phase 2's listener matches; and the helpers `ask_for_link(address)`, `mailed_code`, `mailed_link_path`, `type_code(code = mailed_code)` in `spec/system/session_forms_spec.rb`, which Phases 2 and 3 use.

Removes the opt-out and adds the mark. After this phase the forms keep the document, and the socket is stale: Phase 2 fixes that, and the suite's two existing live-socket examples are expected to fail until it does.

AC-3.1 (plain posts give the same redirects and cookies) is held by the request specs that already post these forms with no Turbo and are not changed: `spec/requests/sign_in_code_spec.rb`, `spec/requests/sign_in_link_spec.rb`, `spec/requests/sessions_spec.rb` and `spec/requests/sign_in_return_spec.rb`.

- [ ] Create `spec/system/session_forms_spec.rb` with the Story 1 examples:

  ```ruby
  require "rails_helper"

  # The typed-code form, the link confirmation and "Sign out" are Turbo forms, so the page each redirects to is a visit a native shell can
  # route, and the page's script ends the document's cable socket so that the next one is made with the new cookie
  # (docs/behavior/live-updates.md, "The host-flag stream"). The test cable adapter delivers inside this process, so these specs exercise
  # Turbo and the page, not Solid Cable's own delivery.
  RSpec.describe "Signing in and out without leaving the document", type: :system do
    include CableStreams

    let(:started) { Game.start!(host: host_account, power: "germany") }
    let(:game) { started.game }
    let(:id) { game.public_id }
    let!(:france) { game.take_seat!("france") }

    # From any page with the header: asks for a link by Turbo visits and a Turbo form, and ends on "Check your email".
    def ask_for_link(address)
      ActionMailer::Base.deliveries.clear
      click_link "Sign in"
      fill_in "Email address", with: address
      with_mail_on do
        click_button "Email me a link"
        expect(page).to have_content("Check your email")
      end
    end

    def mailed_code = ActionMailer::Base.deliveries.last.text_part.body.to_s[/\b(\d{8})\b/, 1]

    def mailed_link_path = ActionMailer::Base.deliveries.last.text_part.body.to_s[%r{/sign-in/link\?\S+}]

    def type_code(code = mailed_code)
      fill_in "Code from the email", with: code
      click_button "Sign in"
    end

    describe "the next page is a visit" do
      it "arrives at the start page after the typed code of an existing account, in the same document" do
        host_account
        with_viewport(360) do
          visit "/"
          mark_document
          ask_for_link("host@example.org")
          type_code

          expect(page).to have_link("Account")
          expect(page).to have_current_path("/")
          expect(same_document?).to be(true)
        end
      end

      it "arrives at the add-a-passkey page after the typed code of a new address, in the same document" do
        with_viewport(360) do
          visit "/"
          mark_document
          ask_for_link("new@example.org")
          type_code

          expect(page).to have_current_path("/account/passkeys/new")
          expect(Account.find_by(email: "new@example.org").sessions.count).to eq(1)
          expect(same_document?).to be(true)
        end
      end

      it "arrives at the start page after the link's confirmation, in the same document" do
        host_account
        with_viewport(360) do
          visit "/"
          mark_document
          ask_for_link("host@example.org")
          turbo_visit(mailed_link_path)
          expect(page).to have_css("h1", text: "Sign in as host@example.org")
          click_button "Sign in"

          expect(page).to have_link("Account")
          expect(page).to have_current_path("/")
          expect(same_document?).to be(true)
        end
      end

      it "arrives at the start page after 'Sign out', in the same document" do
        with_viewport(360) do
          sign_in_browser(host_account)
          visit "/"
          mark_document
          click_link "Account"
          click_button "Sign out"

          expect(page).to have_link("Sign in")
          expect(page).to have_current_path("/")
          expect(Session.count).to eq(0)
          expect(same_document?).to be(true)
        end
      end
    end
  end
  ```

- [ ] Run: `bundle exec rspec spec/system/session_forms_spec.rb` — expect: all four FAIL on `same_document?` (each form is still a full page load).
- [ ] In `app/views/sign_in_checks/show.html.erb`, change the form's opening line to:

  ```erb
  <%= form_with url: sign_in_code_path, class: "stack", data: { session_change: true } do %>
  ```

- [ ] In `app/views/sign_in_links/show.html.erb`, change the form's opening line to:

  ```erb
  <%= form_with url: sign_in_link_path, class: "stack", data: { session_change: true } do %>
  ```

- [ ] In `app/views/accounts/show.html.erb`, change the "Sign out" line to:

  ```erb
  <%= button_to "Sign out", session_path, method: :delete, class: "button button--secondary", form: { data: { session_change: true } } %>
  ```

- [ ] Run: `bundle exec rspec spec/requests/session_forms_spec.rb spec/system/session_forms_spec.rb` — expect: PASS (9 examples).
- [ ] Run: `bundle exec rspec spec/requests/sign_in_code_spec.rb spec/requests/sign_in_link_spec.rb spec/requests/sessions_spec.rb spec/requests/sign_in_return_spec.rb` — expect: PASS, unchanged (AC-3.1).
- [ ] Run: `bundle exec rspec spec/system/host_flags_live_spec.rb` — expect: two examples FAIL. "connects the host page's streams for a browser that was a guest and signed in by the typed code" finds 2 connected sources, not 3, because the socket is still anonymous. "never connects the name on the page reached right after the host signs out" sees `#injected-host-flags` connect, because the document still holds the host's socket. Do not fix either here: Phase 2 does.
- [ ] Commit: `Send the sign-in code, link confirmation and sign-out forms through Turbo (#229)`

---

## Phase 2: A redirected session form ends the document's socket

**Implements:** FR-2, FR-3 (the behavior it relies on) | **Satisfies:** AC-2.1 to AC-2.10, AC-3.2
**Files:** `app/javascript/application.js`, `spec/system/session_forms_spec.rb`, `spec/system/host_flags_live_spec.rb`
**Interfaces:** Consumes: forms marked `data-session-change="true"` (Phase 1); `CableStreams`; `ask_for_link`, `mailed_code`, `mailed_link_path`, `type_code` (Phase 1). Produces: the listener in `app/javascript/application.js`; nothing later phases call.

Writes Story 2's examples, sees them fail on the stale socket, then adds the listener.

- [ ] In `spec/system/host_flags_live_spec.rb`, delete the two examples "never connects the name on the page reached right after the host signs out, because signing out is a full load and the new socket carries no account" and "connects the host page's streams for a browser that was a guest and signed in by the typed code, with Turbo visits around it". Both move to `spec/system/session_forms_spec.rb` below, rewritten.
- [ ] In `spec/system/session_forms_spec.rb`, add these helpers after `type_code`:

  ```ruby
  # A guest's seat page with its two sources connected: the document now holds an anonymous socket.
  def open_seat_page(game_id = id, token = france.last)
    visit "/games/#{game_id}/seat-link?token=#{token}"
    visit "/games/#{game_id}"
    connected(2)
    mark_document
    remember_socket
  end

  def open_hosted_game = find("a.game-card", text: "You host this game").click

  def raise_flag(game_id = id, token = france.last)
    Capybara.using_session(:flagger) do
      with_viewport(360) do
        visit "/games/#{game_id}/seat-link?token=#{token}"
        visit "/games/#{game_id}"
        click_button "This doesn't match the table"
        expect(page).to have_css(".banner--info", text: "You told the host at")
      end
    end
  end

  def flag_banner = have_css(".drift-flag .banner--warning", text: "France says the board doesn't match the table", wait: 5)
  ```

- [ ] In the same file, add this block after the `describe "the next page is a visit"` block and inside the outer `RSpec.describe`:

  ```ruby
  describe "the next socket carries the new account" do
    it "makes the host page live for a guest who signed in by the typed code, with no reload" do
      with_viewport(360) do
        open_seat_page
        ask_for_link("host@example.org")
        type_code
        expect(page).to have_link("Account")
        # On the start page, which draws no stream: the old socket is ended and nothing will reopen one by itself.
        expect(socket_state).to include("old_ready_state" => (be >= 2), "monitor_running" => false)

        open_hosted_game
        connected(3)
        raise_flag
        expect(page).to flag_banner
        expect(same_document?).to be(true)
      end
    end

    it "makes the host page live for a guest who confirmed a link reached by a Turbo visit, with no reload" do
      with_viewport(360) do
        open_seat_page
        ask_for_link("host@example.org")
        turbo_visit(mailed_link_path)
        expect(page).to have_css("h1", text: "Sign in as host@example.org")
        click_button "Sign in"
        expect(page).to have_link("Account")

        open_hosted_game
        connected(3)
        raise_flag
        expect(page).to flag_banner
        expect(same_document?).to be(true)
      end
    end

    it "refuses the host-flag stream on the page reached right after signing out, on a socket that is live and anonymous" do
      with_viewport(360) do
        sign_in_as_host(started)
        visit "/games/#{id}/host"
        connected(3)
        mark_document
        flags = host_flag_name
        status = stream_name("SeatStatusChannel")
        click_link "Account"
        click_button "Sign out"
        expect(page).to have_link("Sign in")
        expect(same_document?).to be(true)

        # On this very page, with no visit in between: the socket is the one that signing out left.
        inject_source("SeatStatusChannel", status, "injected-status") # needs no account, so it shows the socket is live
        inject_host_flag_source(flags)
        expect(page).to have_css("#injected-status[connected]", visible: :all, wait: 5)
        sleep 1.5
        expect(page).to have_no_css("#injected-host-flags[connected]", visible: :all)
      end
    end

    it "accepts the host-flag stream for a second account that confirmed its link in a document signed in as another" do
      host_account
      with_viewport(360) do
        sign_in_browser(make_account(email: "ann@example.org"))
        open_seat_page
        _row, token, _code = SignInLink.issue!("host@example.org")
        turbo_visit("/sign-in/link?token=#{CGI.escape(token)}")
        expect(page).to have_css("h1", text: "Sign in as host@example.org")
        click_button "Sign in"
        expect(page).to have_current_path("/") # "Account" was already in the header, so the address is what shows the form was answered

        open_hosted_game
        connected(3)
        expect(same_document?).to be(true)
      end
    end

    it "lands on the seat page from a saved return address with its streams connected on a new socket" do
      with_viewport(360) do
        open_seat_page
        click_button "Sign in to claim this seat"
        expect(page).to have_current_path("/sign-in")
        ActionMailer::Base.deliveries.clear
        fill_in "Email address", with: "ann@example.org"
        with_mail_on do
          click_button "Email me a link"
          expect(page).to have_content("Check your email")
        end
        type_code

        expect(page).to have_current_path("/games/#{id}")
        expect(page).to have_button("Claim this seat")
        connected(2)
        expect(socket_state).to include("present" => true, "same" => false, "monitor_running" => true)
        expect(same_document?).to be(true)
      end
    end

    # The host link is a saved return address only for a game no account hosts yet. It leads straight to the host page when the same
    # account claimed the game somewhere else before the code was typed.
    it "lands on the host page from a saved host-link return address with all its streams connected and a flag arriving live" do
      legacy = legacy_game(power: "germany")
      old = legacy.game
      seat_token = old.take_seat!("france").last
      with_viewport(360) do
        open_seat_page(old.public_id, seat_token)
        turbo_visit("/games/#{old.public_id}/host-link?token=#{legacy.host_token}")
        expect(page).to have_css("h1", text: "Sign in to claim this game")
        ActionMailer::Base.deliveries.clear
        within("main") { click_link "Sign in" }
        fill_in "Email address", with: "host@example.org"
        with_mail_on do
          click_button "Email me a link"
          expect(page).to have_content("Check your email")
        end
        expect(Game.claim!(old, host_account, legacy.host_token)).to be(true)
        type_code

        expect(page).to have_current_path("/games/#{old.public_id}/host")
        connected(3)
        raise_flag(old.public_id, seat_token)
        expect(page).to flag_banner
        expect(same_document?).to be(true)
      end
    end

    it "does not reuse a socket that was still connecting when the code was accepted" do
      with_viewport(360) do
        open_seat_page
        ask_for_link("host@example.org")
        # Stands a socket that is still connecting in the connection's place, as one opened just before the session changed would be.
        page.evaluate_async_script(<<~JS)
          const done = arguments[arguments.length - 1]
          import("@hotwired/turbo-rails").then(({ cable }) => cable.getConsumer()).then((consumer) => {
            consumer.connection.uninstallEventHandlers() // the real socket's late close event must not reach the connection
            consumer.connection.webSocket.close()
            window.connecting = { readyState: 0, protocol: "", closed: false, close() { this.closed = true; this.readyState = 3 } }
            consumer.connection.webSocket = window.connecting
            done(true)
          })
        JS
        type_code
        expect(page).to have_link("Account")

        expect(evaluate_script("window.connecting.closed")).to be(true)
        open_hosted_game
        connected(3)
        expect(socket_state).to include("present" => true, "monitor_running" => true)
        expect(same_document?).to be(true)
      end
    end

    it "ends the old socket when the saved return address answers an error after the sign-in" do
      with_viewport(360) do
        open_seat_page
        click_button "Sign in to claim this seat"
        expect(page).to have_current_path("/sign-in")
        ActionMailer::Base.deliveries.clear
        fill_in "Email address", with: "ann@example.org"
        with_mail_on do
          click_button "Email me a link"
          expect(page).to have_content("Check your email")
        end
        page.driver.browser.manage.delete_cookie("seat_#{id}") # the seat is gone, so the game's page is the stranger's 404
        type_code

        expect(page).to have_css("h1", text: "We can't find that page.")
        expect(Account.find_by(email: "ann@example.org").sessions.count).to eq(1)
        expect(socket_state["old_ready_state"]).to be >= 2
        expect(same_document?).to be(true)
      end
    end

    it "leaves the socket open when the code is refused" do
      with_viewport(360) do
        open_seat_page
        ask_for_link("host@example.org")
        type_code(mailed_code.tr("0-9", "1-90"))

        expect(page).to have_content("That code didn't work.")
        expect(socket_state).to include("same" => true, "old_ready_state" => 1, "monitor_running" => true)
      end
    end

    it "opens no socket for a document that had none, until a page that draws a stream is visited" do
      with_viewport(360) do
        sign_in_browser(host_account)
        visit "/"
        mark_document
        click_link "Account"
        click_button "Sign out"
        expect(page).to have_link("Sign in")
        expect(socket_state).to include("present" => false)

        ask_for_link("host@example.org")
        type_code
        expect(page).to have_link("Account")
        expect(socket_state).to include("present" => false)

        open_hosted_game
        connected(3)
        expect(same_document?).to be(true)
      end
    end

    it "keeps the socket when 'Sign out of other devices' is used" do
      with_viewport(360) do
        sign_in_as_host(started)
        visit "/games/#{id}/host"
        connected(3)
        remember_socket
        click_link "Account"
        # The form redirects to the page it is on, so a mark set on the next load shows the form was answered before the socket is read.
        execute_script("addEventListener('turbo:load', () => document.body.setAttribute('data-loaded-again', ''), { once: true })")
        click_button "Sign out of other devices"

        expect(page).to have_css("body[data-loaded-again]")
        expect(page).to have_current_path("/account")
        expect(socket_state).to include("same" => true, "old_ready_state" => 1)
      end
    end
  end
  ```

- [ ] Run: `bundle exec rspec spec/system/session_forms_spec.rb -e "the next socket carries the new account"` — expect these to FAIL, each on the stale or reused socket:
  - "makes the host page live ... typed code" and "... confirmed a link": `connected(3)` finds 2.
  - "refuses the host-flag stream ...": `#injected-host-flags` connects.
  - "accepts the host-flag stream for a second account": `connected(3)` finds 2.
  - "lands on the seat page ...": `"same" => false` is not met.
  - "lands on the host page ...": `connected(3)` finds 2.
  - "does not reuse a socket that was still connecting": `window.connecting.closed` is false.
  - "ends the old socket when the saved return address answers an error": the old socket's state is 1.

  And these to PASS already, because they pin what must not happen: "leaves the socket open when the code is refused", "opens no socket for a document that had none", "keeps the socket when 'Sign out of other devices' is used".
- [ ] Replace `app/javascript/application.js` with:

  ```js
  // Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
  import { cable } from "@hotwired/turbo-rails"
  import "controllers"

  // Mobile Safari applies :active on touch only when the page has a touchstart listener. This one does nothing and is passive, so it never delays scrolling.
  document.addEventListener("touchstart", () => {}, { passive: true })

  // A form that starts or ends an account session ends this document's cable connection when its own request is redirected, which is
  // when the session changed. The next stream element to subscribe opens a new socket, made with the new cookie
  // (docs/behavior/live-updates.md, "The host-flag stream"). disconnect() stops the reconnecting and closes an open socket; a socket that is
  // still connecting carries the old cookie too and disconnect() leaves it alone, so it is closed by hand.
  document.addEventListener("turbo:submit-end", async (event) => {
    if (!event.target.matches("form[data-session-change]") || !event.detail.fetchResponse?.redirected) return

    const consumer = await cable.getConsumer()
    consumer.disconnect()
    consumer.connection.webSocket?.close()
  })
  ```

- [ ] Run: `bundle exec rspec spec/system/session_forms_spec.rb` — expect: PASS (15 examples).
- [ ] Prove three parts of the listener are each needed, restoring the file after each:
  - Change `fetchResponse?.redirected` to `success` and run `bundle exec rspec spec/system/session_forms_spec.rb -e "answers an error"` — expect FAIL.
  - Delete the `consumer.connection.webSocket?.close()` line and run `bundle exec rspec spec/system/session_forms_spec.rb -e "still connecting"` — expect FAIL.
  - Delete the `consumer.disconnect()` line and run `bundle exec rspec spec/system/session_forms_spec.rb -e "typed code, with no reload"` — expect FAIL (the monitor still runs).
  - Run `git diff app/javascript/application.js` and confirm the file is as written above.
- [ ] Run: `bundle exec rspec spec/system/host_flags_live_spec.rb spec/system/passkey_sign_in_spec.rb spec/system/catch_up_spec.rb spec/system/live_status_spec.rb spec/requests/order_pickers_spec.rb` — expect: PASS (the other live specs and the import-map pin list are untouched).
- [ ] Commit: `End the document's cable socket when a session form is redirected (#229)`

---

## Phase 3: Nothing kept from before the session change is shown after it

**Implements:** FR-1, FR-2 (their consequences for the pages around them) | **Satisfies:** AC-3.6, AC-3.7, AC-3.8
**Files:** `spec/system/session_forms_spec.rb`
**Interfaces:** Consumes: `ask_for_link`, `type_code` (Phase 1); `CableStreams`. Produces: nothing.

Three guards for behavior that Turbo already gives a Turbo form: its snapshot cache is cleared after a form that is not a GET, and the page's form token is replaced with the new session's. They are expected to pass when written; they exist so that a later change to these forms or to Turbo cannot quietly break them. No implementation step follows.

- [ ] In `spec/system/session_forms_spec.rb`, add this block after the `describe "the next socket carries the new account"` block and inside the outer `RSpec.describe`:

  ```ruby
  describe "pages from before the session change" do
    it "shows no signed-in page on Back after signing out" do
      with_viewport(360) do
        sign_in_browser(host_account)
        visit "/"
        expect(page).to have_link("Account") # this start page is drawn signed in, and Turbo keeps a snapshot of it on the visit below
        mark_document
        click_link "Account"
        click_button "Sign out"
        expect(page).to have_link("Sign in")

        # Straight back to the start page this began on, which was drawn signed in. Signing out cleared its snapshot, so it is fetched
        # again. The page being left is a start page too, so a mark on its body shows when the restored page has replaced it.
        execute_script("document.body.setAttribute('data-before-back', ''); history.go(-2)")
        expect(page).to have_no_css("body[data-before-back]")
        expect(page).to have_current_path("/")
        expect(page).to have_link("Sign in to host a game")
        expect(page).to have_no_link("Account")

        page.go_forward # the account page: fetched again, and it sends a signed-out browser to sign in
        expect(page).to have_current_path("/sign-in")
        expect(page).to have_field("Email address")
        expect(same_document?).to be(true)
      end
    end

    it "shows the start page as signed in on Back after signing in by the typed code" do
      host_account
      with_viewport(360) do
        visit "/"
        expect(page).to have_link("Sign in") # drawn signed out, and kept as a snapshot on the visit below
        mark_document
        ask_for_link("host@example.org")
        type_code
        expect(page).to have_link("Account")

        # Past "Check your email" and the sign-in page, to the start page this began on. The page being left is a signed-in start page too,
        # so a mark on its body shows when the restored page has replaced it.
        execute_script("document.body.setAttribute('data-before-back', ''); history.go(-3)")
        expect(page).to have_no_css("body[data-before-back]")
        expect(page).to have_current_path("/")
        expect(page).to have_link("Account")
        expect(page).to have_no_link("Sign in")
        expect(same_document?).to be(true)
      end
    end
  end

  # Adding a passkey needs a relying-party id, so this runs on localhost with a virtual authenticator, and with forgery protection on,
  # which the test environment otherwise turns off: the page reached after the code must carry the new session's form token.
  describe "the form token after the session changes", localhost: true do
    around do |example|
      original = ActionController::Base.allow_forgery_protection
      ActionController::Base.allow_forgery_protection = true
      example.run
    ensure
      ActionController::Base.allow_forgery_protection = original
    end

    it "accepts a passkey added straight after a typed-code sign-in, with no reload" do
      with_virtual_authenticator do
        visit "/"
        mark_document
        ask_for_link("new@example.org")
        type_code
        expect(page).to have_current_path("/account/passkeys/new")

        click_button "Add a passkey on this device"
        expect(page).to have_current_path("/account")
        expect(page).to have_content("Added")
        expect(Passkey.count).to eq(1)
        expect(same_document?).to be(true)
      end
    end
  end
  ```

- [ ] Run: `bundle exec rspec spec/system/session_forms_spec.rb` — expect: PASS (18 examples). If the first Back example finds "Account" on the restored start page, a snapshot survived the sign-out: that is a defect in the feature, not a test to loosen. Stop and use `sdd-superpowers:systematic-debugging`.
- [ ] Commit: `Guard Back and the form token after a session change through Turbo (#229)`

---

## Phase 4: The documents say what is true now

**Implements:** FR-3 (the statement), FR-5 | **Satisfies:** AC-3.5
**Files:** `docs/behavior/live-updates.md`, `app/channels/application_cable/connection.rb`, `spec/system/passkey_sign_in_spec.rb`, `CHANGELOG.md`
**Interfaces:** Consumes: the behavior of Phases 1 and 2. Produces: nothing.

Rewrites the rule where it lives and corrects the places that restate it. `app/javascript/controllers/passkey_controller.js` is read and left as it is: its comment speaks only of the passkey sign-in, which still ends in a full load.

- [ ] In `docs/behavior/live-updates.md`, under "The host-flag stream", replace the whole bullet that begins `- **A browser that signs in or out reaches its next page by a full load.**` with:

  ```markdown
  - **A browser that signs in or out gets a new socket.** An open socket keeps the account it was identified with at its handshake, and Turbo Drive keeps one socket across visits, so a phone that opened a seat page as a guest and then signed in would keep an anonymous socket, and the host page's subscription would be rejected until a reload. The code form, the link form and the sign-out button are Turbo forms marked `data-session-change`, so the page each redirects to is a visit a native shell can route (`native-shells.md`). When such a form's own request is redirected, the page's script (`app/javascript/application.js`) ends the document's connection, and the next stream element to subscribe opens a new socket, made with the new cookie.
    - **The redirect is the sign.** Each of the three controllers redirects exactly when it has started or ended a session, and draws a page with an error status otherwise. The status of the page the redirect lands on is not used: a saved return address can answer 404 or 429 after the cookie has changed. Turbo draws such an error page in place, so the address bar keeps the form's address.
    - **The socket is ended in any state.** The script stops the connection's reconnecting and closes its socket whether it is open or still connecting, because a socket that was connecting when the session changed carries the old cookie. A document that has no socket is left without one.
    - **It relies on the landing page's stream elements being new.** None of the three forms' pages draws a stream, no stream element is kept across visits, and none of the three redirects lands on the page it left. An element that survived the visit would not subscribe again, so a change to any of these facts needs this rule looked at again.
    - **Without JavaScript** the forms are ordinary posts, and the full page load that follows makes the new socket.
    - **The passkey sign-in** is a script's own navigation and ends in a full page load, which makes a new socket too.
    - A `turbo-visit-control` reload on the host page was left out because Turbo applies it to a refresh too, which would turn every refresh into a full reload and lose the morph.
  ```

- [ ] In the same section, in the bullet that begins `- **Limits.**`, add this sentence at the end of the bullet:

  ```markdown
  A reopen that Action Cable had already scheduled when a session form is redirected (its half-second wait after a close, or its short wait after the page becomes visible) still opens a socket by itself, after the cookie changed and so with the right account, even on a page that draws no stream.
  ```

- [ ] In `app/channels/application_cable/connection.rb`, replace the last two lines of the header comment (from `# identifies. The identity is the one at the handshake:` to the line ending `"The host-flag stream").`) with:

  ```ruby
  # identifies. The identity is the one at the handshake: a browser that signs in or out ends its document's socket or leaves the
  # document, so its next socket carries the new cookie (docs/behavior/live-updates.md, "The host-flag stream").
  ```

- [ ] In `spec/system/passkey_sign_in_spec.rb`, change the comment on the line `expect(page).to have_link("Sign in") # signing out is a full page load: wait for it before visiting another page` to:

  ```ruby
        expect(page).to have_link("Sign in") # signing out is a Turbo visit: wait for it before visiting another page
  ```

- [ ] In `CHANGELOG.md`, under "Unreleased", "Changed", add:

  ```markdown
  - Signing in with the typed code or the emailed link, and signing out, no longer reload the page (#229). The three forms are sent through Turbo, so inside a native shell the page each leads to arrives as a normal visit: the right title, a sheet where the navigation rules make it one, and the stack reset at the start page. The host page stays live after a sign-in as before: when one of the three forms is redirected, the page ends its cable socket and the next page that subscribes opens a new one with the new cookie (`docs/behavior/live-updates.md`, "The host-flag stream"). Signing in with a passkey still reloads the page. Nothing changes on screen in a browser, and with JavaScript off the forms work as before.
  ```

- [ ] Run: `grep -rn "full load\|full page load" app spec docs --include="*.rb" --include="*.js" --include="*.erb" --include="*.md" | grep -v "docs/specs/"` — expect: only lines that are about the Dismiss button, the passkey sign-in, or the no-JavaScript case. Read each remaining line and confirm it (the review item of FR-5).
- [ ] Run: `bundle exec rspec spec/docs` — expect: PASS (every pointer leads to a real heading; no retired spec is cited).
- [ ] Commit: `Say in the documents that a session change ends the socket (#229)`

---

## Phase 5: Integration verification

**Implements:** All FRs | **Satisfies:** All ACs

- [ ] Run the full suite: `bundle exec rspec` — expect: 0 failures.
- [ ] Run the linter: `bin/rubocop` — expect: no offenses.
- [ ] Walk the Quickstart below in a browser.
- [ ] Run `sdd-superpowers:sdd-review` (implementation mode) against `spec.md` while the spec folder still exists, and apply its findings.
- [ ] Retire the working documents, as root `AGENTS.md`, "Specs", requires of the pull request that ships the feature: `git rm -r docs/specs/229-session-forms-through-turbo`, then run `bundle exec rspec spec/docs` — expect: PASS.
- [ ] Commit: `Retire the spec and plan: their rules are in docs/behavior/live-updates.md (#229)`
- [ ] Open the pull request for `web/` only, closing #229. It changes no screen and nothing a person can see in a browser, so it carries no screenshots or GIF; say so in the description. Note for the shell's side (#213): the three forms now arrive as Turbo visits, and the stale "Check your email" page beneath the add-a-passkey sheet is #233's.

---

## Quickstart Validation

With `bin/dev` running and mail delivery set up as `README.md` describes (or the code read from the development log's one deliberate line):

1. Open a game's seat link as a guest in a browser with the developer tools' Network panel open, filtered to "WS". One `/cable` socket is open.
2. Tap "Sign in", ask for a link for the address that hosts the game, type the code. The page changes to the start page with no document reload (the Network panel's log is not cleared), and the `/cable` socket closes.
3. Open the hosted game's card. A new `/cable` socket opens. In another browser, flag the board from a seat: the banner appears on the host page without a reload.
4. Open "Account" and tap "Sign out". The start page shows "Sign in", with no document reload, and the socket closes.
5. Press Back twice. The account page sends you to sign in; no page shows "Account".
6. Turn JavaScript off, sign in with the typed code and sign out: both work as full page loads.
