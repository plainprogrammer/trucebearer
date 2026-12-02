require "rails_helper"

# A board flag reaches an open host page without a reload, and goes from it the same way. The test cable adapter delivers inside this
# process, so these specs exercise Turbo and the page, not Solid Cable's own delivery (docs/behavior/live-updates.md, "The host-flag stream").
RSpec.describe "Board flags on the host page, live", type: :system do
  let(:started) { Game.start!(host: host_account, power: "germany") }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let!(:france) { game.take_seat!("france") }

  def connected(count) = expect(page).to have_css("turbo-cable-stream-source[connected]", count: count, visible: :all, wait: 5)

  # The host page's three sources are connected, and a marker on the window shows later that the document was never reloaded.
  def open_host_page
    sign_in_as_host(started)
    visit "/games/#{id}/host"
    connected(3)
    execute_script("window.sameDocument = true")
  end

  def same_document? = evaluate_script("window.sameDocument === true")

  def france_flags(note = "My fleet is in Gascony, not Brest")
    Capybara.using_session(:france) do
      with_viewport(360) do
        visit "/games/#{id}/seat-link?token=#{france.last}"
        visit "/games/#{id}"
        find_field("What looks wrong? (optional)").fill_in(with: note)
        click_button "This doesn't match the table"
        expect(page).to have_css(".banner--info", text: "You told the host at")
      end
    end
  end

  # Closes or reopens the page's Action Cable consumer, through the module turbo-rails exports (as the catch-up spec does).
  def socket(action)
    page.evaluate_async_script(<<~JS, action)
      const [action, done] = [arguments[0], arguments[arguments.length - 1]]
      import("@hotwired/turbo-rails").then(({ cable }) => cable.getConsumer()).then((consumer) => { consumer[action](); done(true) })
    JS
  end

  # Counts the refresh messages this page has been sent (the status stream's snapshot, sent on every subscribe, is not one), so "nothing
  # arrived" and "a refresh arrived" are different things to the test.
  def count_renders
    execute_script(<<~JS)
      window.renders = 0
      document.addEventListener("turbo:before-stream-render", (event) => {
        if (event.target.getAttribute("action") === "refresh") window.renders++
      })
    JS
  end

  def renders = evaluate_script("window.renders")

  def host_flag_name = find("turbo-cable-stream-source[channel='HostFlagsChannel']", visible: :all)["signed-stream-name"]

  # Puts a stream element naming the host-flag stream into the page, as a seat that copied the name from a host's screen would.
  def inject_host_flag_source(name)
    execute_script(<<~JS, name)
      const source = document.createElement("turbo-cable-stream-source")
      source.setAttribute("channel", "HostFlagsChannel")
      source.setAttribute("signed-stream-name", arguments[0])
      source.id = "injected-host-flags"
      document.body.appendChild(source)
    JS
  end

  it "shows a banner for a flag a seat raises in another browser, without a reload" do
    with_viewport(360) do
      open_host_page
      expect(page).to have_no_css(".drift-flag")

      france_flags

      expect(page).to have_css(".drift-flag .banner--warning", text: "France says the board doesn't match the table", wait: 5)
      expect(page).to have_css(".drift-flag", text: %(Note: "My fleet is in Gascony, not Brest"))
      expect(same_document?).to be(true)
    end
  end

  it "takes the banner away when another host browser dismisses the flag, and when a board edit ends it" do
    game.flag_board!(france.first, 1, nil)
    england = game.take_seat!("england").first
    with_viewport(360) do
      open_host_page
      expect(page).to have_css(".drift-flag", count: 1)
      game.flag_board!(england, 1, nil)
      expect(page).to have_css(".drift-flag", count: 2, wait: 5)

      Capybara.using_session(:dismisser) do
        with_viewport(360) do
          sign_in_as_host(started)
          within(".drift-flag", text: "France says") { click_button "Dismiss" }
          expect(page).to have_css(".banner--info", text: "Dismissed France's flag.")
        end
      end
      expect(page).to have_css(".drift-flag", count: 1, wait: 5)
      expect(page).to have_no_css(".drift-flag", text: "France says")

      game.edit_position!(1, { "action" => "unit_added", "power" => "england", "type" => "army", "province" => "wal", "coast" => nil })
      expect(page).to have_no_css(".drift-flag", wait: 5)
      expect(same_document?).to be(true)
    end
  end

  it "keeps the dismissing phone's own banner after its broadcast has had time to arrive" do
    game.flag_board!(france.first, 1, nil)
    with_viewport(360) do
      open_host_page
      click_button "Dismiss"
      expect(page).to have_css(".banner--info", text: "Dismissed France's flag. The board is unchanged.")
      connected(3)

      sleep 1.5 # longer than the refresh debounce and the cable's delivery
      expect(page).to have_css(".banner--info", text: "Dismissed France's flag. The board is unchanged.")
      expect(page).to have_no_css(".drift-flag")
    end
  end

  it "shows a banner raised while the socket was closed once it comes back, and re-renders nothing when nothing was missed" do
    with_viewport(360) do
      open_host_page
      count_renders
      socket("disconnect")
      expect(page).to have_no_css("turbo-cable-stream-source[connected]", visible: :all)
      socket("connect")
      connected(3)
      sleep 0.5
      expect(renders).to eq(0) # the page was current: the catch-up sends nothing

      socket("disconnect")
      expect(page).to have_no_css("turbo-cable-stream-source[connected]", visible: :all)
      game.flag_board!(france.first, 1, "raised while away") # this page is not listening
      expect(page).to have_no_css(".drift-flag")
      socket("connect")

      expect(page).to have_css(".drift-flag", text: "France says the board doesn't match the table", wait: 10)
      expect(same_document?).to be(true)
    end
  end

  it "never connects a stream element that a seat's browser holds with the host page's real name" do
    with_viewport(360) do
      open_host_page
      name = host_flag_name
      click_on "Reveal orders" # a page with no host-flag source of its own, reached by a Turbo visit that keeps the host's socket
      expect(page).to have_current_path(%r{/host/phases/1/reveal\z})
      expect(page).to have_no_css("turbo-cable-stream-source[channel='HostFlagsChannel']", visible: :all)
      inject_host_flag_source(name) # control: the host's own browser connects it, so the injection works
      expect(page).to have_css("#injected-host-flags[connected]", visible: :all, wait: 5)

      Capybara.using_session(:seat) do
        with_viewport(360) do
          visit "/games/#{id}/seat-link?token=#{france.last}"
          visit "/games/#{id}"
          connected(2)
          inject_host_flag_source(name)
          sleep 1.5
          expect(page).to have_no_css("#injected-host-flags[connected]", visible: :all)
          expect(page).to have_css("turbo-cable-stream-source[connected]", count: 2, visible: :all) # its own two sources are unaffected
        end
      end
    end
  end

  it "never connects the name on the page reached right after the host signs out, because signing out is a full load and the new socket carries no account" do
    with_viewport(360) do
      open_host_page
      name = host_flag_name
      click_link "Account"
      click_button "Sign out"
      expect(page).to have_link("Sign in")

      inject_host_flag_source(name) # on this very page: no visit in between, so the socket is the one signing out made
      sleep 1.5
      expect(page).to have_no_css("#injected-host-flags[connected]", visible: :all)
    end
  end

  it "connects the host page's streams for a browser that was a guest and signed in by the typed code, with Turbo visits around it" do
    ActionMailer::Base.deliveries.clear
    host_account
    with_viewport(360) do
      visit "/games/#{id}/seat-link?token=#{france.last}"
      visit "/games/#{id}"
      connected(2) # an anonymous socket, opened on a seat page
      click_link "Sign in"
      fill_in "Email address", with: "host@example.org"
      with_mail_on do
        click_button "Email me a link"
        expect(page).to have_content("Check your email")
      end
      fill_in "Code from the email", with: ActionMailer::Base.deliveries.last.text_part.body.to_s[/\b(\d{8})\b/, 1]
      click_button "Sign in" # a full page load, so the next socket is made with the new cookie
      expect(page).to have_link("Account")

      find("a.game-card", text: "You host this game").click # the host's game card, a Turbo visit from the home page
      connected(3)

      france_flags
      expect(page).to have_css(".drift-flag .banner--warning", text: "France says the board doesn't match the table", wait: 5)
    end
  end
end

# Signing in by passkey is a JavaScript navigation, so it needs its own run, on localhost and with a virtual authenticator.
RSpec.describe "Board flags on the host page after a passkey sign-in", type: :system, localhost: true do
  let(:started) { Game.start!(host: host_account, power: "germany") }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let!(:france) { game.take_seat!("france") }

  it "connects the host page's streams for a browser that was a guest and signed in with a passkey" do
    with_virtual_authenticator do
      sign_in_by_email_link("host@example.org")
      visit "/account/passkeys/new"
      click_button "Add a passkey on this device"
      expect(page).to have_content("Added")
      click_button "Sign out"
      expect(page).to have_link("Sign in")

      with_viewport(360) do
        visit "/games/#{id}/seat-link?token=#{france.last}"
        visit "/games/#{id}"
        expect(page).to have_css("turbo-cable-stream-source[connected]", count: 2, visible: :all, wait: 5)
        click_link "Sign in"
        click_button "Sign in with a passkey"
        expect(page).to have_link("Account")

        find("a.game-card", text: "You host this game").click
        expect(page).to have_css("turbo-cable-stream-source[connected]", count: 3, visible: :all, wait: 5)
      end
    end
  end
end
