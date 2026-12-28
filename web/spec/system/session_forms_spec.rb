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
        unfold_board_check
        click_button "This doesn't match the table"
        expect(page).to have_css(".banner--info", text: "You told the host at")
      end
    end
  end

  def flag_banner = have_css(".drift-flag .banner--warning", text: "France says the board doesn't match the table", wait: 5)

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
        expect(page).to have_current_path("/sign-in/check") # Turbo draws a failed form response in place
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
        # click_link can return before the visit has loaded, so wait for what only the account page draws: a listener armed sooner could
        # be spent on that visit's own load.
        expect(page).to have_button("Sign out of other devices")
        expect(page).to have_current_path("/account")
        # The form redirects to the page it is on, so a mark set on the next load shows the form was answered before the socket is read.
        execute_script("addEventListener('turbo:load', () => document.body.setAttribute('data-loaded-again', ''), { once: true })")
        click_button "Sign out of other devices"

        expect(page).to have_css("body[data-loaded-again]")
        expect(page).to have_current_path("/account")
        expect(socket_state).to include("same" => true, "old_ready_state" => 1)
      end
    end
  end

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
end
