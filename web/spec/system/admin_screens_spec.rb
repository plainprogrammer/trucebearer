require "rails_helper"

# The admin area and the invitation pages at phone width: 44 by 44 controls, no sideways scroll, and the longest address an
# account can hold staying inside its row. And one invitation, from the admin's link to the invited person's first game.
RSpec.describe "The admin area in a browser", type: :system do
  def tappable = "a:not(p a), button, input:not([type=hidden]), select"

  def tolerance = 0.5

  # Text can spill out of a box without moving the page's edge, so each element is measured, not the page alone.
  def measure_screen(label, width)
    expect(evaluate_script("window.innerWidth")).to eq(width)
    expect(page).to have_css("h1")

    widths = evaluate_script("({ scroll: document.documentElement.scrollWidth, client: document.documentElement.clientWidth })")
    expect(widths["scroll"]).to be <= widths["client"], "#{label} scrolls sideways at #{width}"

    spilling = evaluate_script(<<~JS)
      Array.from(document.querySelectorAll("main, main *, .banner")).filter((el) => {
        if (el.matches("input") || el.closest("svg") || el.clientWidth === 0) return false;
        const r = el.getBoundingClientRect();
        return el.scrollWidth > el.clientWidth + 1 || r.right > window.innerWidth + 0.5 || r.left < -0.5;
      }).map((el) => `${el.tagName}.${el.className} "${el.textContent.trim().slice(0, 40)}"`)
    JS
    expect(spilling).to be_empty, "#{label} spills at #{width}: #{spilling.join(', ')}"

    controls = evaluate_script(<<~JS)
      Array.from(document.querySelectorAll(":is(main, .app-actions) :is(#{tappable})")).map((el) => {
        const r = el.getBoundingClientRect();
        return { name: el.textContent.trim() || el.className || el.tagName, width: r.width, height: r.height };
      })
    JS
    too_small = controls.select { |c| c["width"] < 44 - tolerance || c["height"] < 44 - tolerance }
    expect(too_small).to be_empty, "#{label} under 44 by 44 at #{width}: #{too_small.map { |c| "#{c['name']} #{c['width'].round(1)}x#{c['height'].round(1)}" }.join(', ')}"
  end

  # The longest address an account can hold, 254 characters, with nothing in it a browser would break a line at.
  def long_address(letter) = "#{letter * 64}@#{letter * 61}.#{letter * 63}.#{letter * 59}.org"

  around do |example|
    saved = ENV[InviteOnly::VARIABLE]
    ENV[InviteOnly::VARIABLE] = "true"
    example.run
  ensure
    ENV[InviteOnly::VARIABLE] = saved
  end

  [ 360, 320 ].each do |width|
    it "fits each admin page and each invitation page on a phone #{width} wide" do
      expect(long_address("a").length).to eq(Account::EMAIL_LIMIT)
      admin = make_account(email: long_address("a"), admin: true)
      invited = make_account(email: long_address("b"), host_invited_at: Time.current)
      hosting = make_account(email: long_address("c"))
      Game.start!(power: "england", host: hosting, name: "W" * Game::NAME_LIMIT)
      pending_one, token = Invitation.make!(sent_by: admin, email: long_address("d"))
      used, used_token = Invitation.make!(sent_by: admin)
      used.accept!(make_account(email: long_address("e")))
      withdrawn, = Invitation.make!(sent_by: admin)
      withdrawn.withdraw!

      sign_in_browser(admin)
      with_viewport(width) do
        { "account" => "/account", "admin" => "/admin", "invitations" => "/admin/invitations", "invite" => "/admin/invitations/new",
          "withdraw" => "/admin/invitations/#{pending_one.id}/withdraw", "delete" => "/admin/invitations/#{used.id}/delete",
          "hosts" => "/admin/hosts", "remove host right" => "/admin/hosts/#{invited.id}/remove", "games" => "/admin/games",
          "already able" => "/invitation?token=#{token}", "used" => "/invitation?token=#{used_token}" }.each do |label, path|
          visit path
          measure_screen(label, width)
        end

        with_mail_on do
          visit "/admin/invitations/new"
          measure_screen("invite, mail on", width)
          fill_in "Email address", with: long_address("f")
          click_button "Email an invitation"
          expect(page).to have_css(".banner", text: "Invitation sent to")
          measure_screen("invitation sent", width)
        end

        visit "/admin/invitations/new"
        click_button "Make a link to send yourself"
        expect(page).to have_css(".qr-card svg[role=img]")
        measure_screen("link", width)
      end

      Capybara.reset_sessions!
      with_viewport(width) do
        visit "/invitation?token=#{token}"
        measure_screen("invitation, signed out", width)

        sign_in_browser(make_account(email: long_address("g")))
        visit "/invitation?token=#{token}"
        expect(page).to have_button("Accept invitation")
        measure_screen("invitation, signed in", width)
      end
    end
  end

  it "takes an invitation from the admin's link to the invited person's first game" do
    admin = make_account(email: "admin@example.org", admin: true)
    link = nil

    using_session(:admin) do
      sign_in_browser(admin)
      visit "/admin/invitations/new"
      click_button "Make a link to send yourself"
      link = find(".qr-card__link").text
    end

    using_session(:invited) do
      visit URI(link).request_uri
      expect(page).to have_content("Sign in to accept.")
      within("main") { click_link "Sign in" }
      sign_in_by_email_link("new@example.org") # returns to the invitation, which offers to accept
      click_button "Accept invitation"
      expect(page).to have_css(".banner", text: "Your account can now create games.")

      click_link "Create a game"
      click_button "England"
      expect(page).to have_css(".qr-card svg[role=img]")
    end

    expect(Account.find_by!(email: "new@example.org").hosted_games.count).to eq(1)
  end
end
