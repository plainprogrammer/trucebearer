require "rails_helper"

# The admin area and the invitation pages at phone width, for the pull request: screenshots, and one clip from making a link
# to accepting it. Tagged media: true, so it runs only with MEDIA=1 (bin/pr-media); a normal run and CI skip it.
RSpec.describe "Pull request media: inviting a host", type: :system, media: true do
  around do |example|
    saved = ENV[InviteOnly::VARIABLE]
    ENV[InviteOnly::VARIABLE] = "true"
    example.run
  ensure
    ENV[InviteOnly::VARIABLE] = saved
  end

  def shoot(name, path)
    visit path
    expect(page).to have_css("h1")
    media.screenshot(name)
  end

  it "captures the admin's lists, both ways of inviting, accepting, and the refusals" do
    admin = make_account(email: "admin@example.org", admin: true)
    make_account(email: "bea@example.org", host_invited_at: 3.days.ago)
    host = make_account(email: "cal@example.org")
    Game.start!(power: "england", host: host, name: "Friday group")
    Game.start!(power: "england", host: host, name: "Last winter").game.retire!
    Invitation.make!(sent_by: admin, email: "dee@example.org")
    used, used_token = Invitation.make!(sent_by: admin, email: "eve@example.org")
    used.accept!(make_account(email: "eve@example.org"))
    link = nil

    using_session(:admin) do
      sign_in_browser(admin)
      with_viewport(360, 720) do
        shoot "admin-home", "/admin"
        shoot "admin-hosts", "/admin/hosts"
        shoot "admin-games", "/admin/games"
        shoot "admin-invitations", "/admin/invitations"

        with_mail_on do
          shoot "admin-invite", "/admin/invitations/new"
          fill_in "Email address", with: "fay@example.org"
          click_button "Email an invitation"
          expect(page).to have_css(".banner", text: "Invitation sent to fay@example.org.")
          media.screenshot("admin-invite-sent")
        end

        visit "/admin/invitations/new"
        expect(page).to have_button("Make a link to send yourself")
        media.screenshot("admin-invite-no-mail")
        media.frame("invite-and-accept")
        click_button "Make a link to send yourself"
        expect(page).to have_css(".qr-card svg[role=img]")
        link = find(".qr-card__link").text
        media.screenshot("admin-invite-link")
        media.frame("invite-and-accept")
      end
    end

    using_session(:invited) do
      with_viewport(360, 720) do
        visit URI(link).request_uri
        expect(page).to have_content("Sign in to accept.")
        media.screenshot("invitation-signed-out")
        media.frame("invite-and-accept")

        sign_in_browser(make_account(email: "new@example.org"))
        shoot "create-refused", "/games/new"
        visit URI(link).request_uri
        expect(page).to have_button("Accept invitation")
        media.screenshot("invitation-signed-in")
        media.frame("invite-and-accept")

        click_button "Accept invitation"
        expect(page).to have_css(".banner", text: "Your account can now create games.")
        media.screenshot("invitation-accepted")
        media.frame("invite-and-accept")

        shoot "invitation-used", "/invitation?token=#{used_token}"
      end
    end

    media.finish("invite-and-accept")
  end
end
