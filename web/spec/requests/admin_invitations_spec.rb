require "rails_helper"

RSpec.describe "Inviting hosts from the admin area", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:admin) { make_admin }
  let(:phone) { admin_phone(admin) }
  let(:capped) { "That address has had 3 invitations in the last day. Make a link instead." }
  let(:no_mail) { "This server sends no email. Make a link and send it yourself." }

  before { ActionMailer::Base.deliveries.clear }

  def body = phone.response.body
  def page = Nokogiri::HTML5(phone.response.body)
  def email_invitation(address) = phone.post("/admin/invitations/email", params: { email: address })
  def invite(**attributes) = Invitation.make!(sent_by: admin, **attributes).first
  def rows = page.css("main [data-invitation]").map { |node| node.text.squish }

  def follow
    phone.follow_redirect!
    body
  end

  def expect_list_with(words)
    expect(phone.response).to have_http_status(:see_other)
    expect(redirect_path(phone)).to eq("/admin/invitations")
    expect(follow).to include(CGI.escapeHTML(words))
  end

  it "links the account page to the admin area for an admin only" do
    phone.get "/account"
    expect(page.at_css("main a[href='/admin']").text.strip).to eq("Admin")

    other = sign_in_session(make_account(email: "someone@example.org")).first
    other.get "/account"
    expect(other.response.body).not_to include("/admin")
  end

  it "keeps every admin page out of every cache" do
    phone.get "/admin/invitations"

    expect(phone.response.headers["Cache-Control"]).to eq("no-store")
    expect(page.at_css("meta[name=turbo-cache-control]")["content"]).to eq("no-cache")
  end

  describe "by email" do
    around { |example| with_mail_on(host: "play.example.org") { example.run } }

    it "stores one invitation, sends one email and says where it went" do
      freeze_time do
        expect { email_invitation("  Bob@Example.org ") }.to change(Invitation, :count).by(1)

        expect(Invitation.last).to have_attributes(email: "bob@example.org", sent_by: admin, expires_at: 14.days.from_now)
        expect(ActionMailer::Base.deliveries.map(&:to)).to eq([ [ "bob@example.org" ] ])
        expect_list_with("Invitation sent to bob@example.org.")
      end
    end

    it "asks for an email address when it gets anything else" do
      [ "bob", "", [ "bob@example.org" ], { "a" => "bob@example.org" } ].each do |value|
        expect { email_invitation(value) }.not_to change(Invitation, :count)

        expect(phone.response).to have_http_status(:unprocessable_content), value.inspect
        expect(body).to include("Enter an email address.")
      end
      expect(ActionMailer::Base.deliveries).to be_empty
    end

    it "withdraws the invitation when the mail server fails, having committed it first" do
      phone
      transactions = ActiveRecord::Base.connection.open_transactions
      allow(InvitationMailer).to receive(:invite) do
        expect(ActiveRecord::Base.connection.open_transactions).to eq(transactions)
        expect(Invitation.count).to eq(1)
        raise Errno::ECONNREFUSED
      end

      email_invitation("bob@example.org")

      expect(phone.response).to have_http_status(:unprocessable_content)
      expect(body).to include("That email couldn&#39;t be sent. Try again, or make a link.")
      expect(Invitation.last.state).to eq(:withdrawn)
    end

    it "takes 3 posts a day for one address, whatever is done with the records" do
      [ "bob@example.org", " BOB@example.org", "Bob@Example.org " ].each { |address| email_invitation(address) }
      Invitation.find_each { |row| row.withdraw! && row.delete_finished! }
      ActionMailer::Base.deliveries.clear

      expect { email_invitation("bob@example.org") }.not_to change(Invitation, :count)
      expect(phone.response).to have_http_status(:too_many_requests)
      expect(body).to include(capped)
      expect(ActionMailer::Base.deliveries).to be_empty

      email_invitation("carol@example.org")
      expect(phone.response).to have_http_status(:see_other)

      travel 25.hours
      email_invitation("bob@example.org")
      expect(Invitation.where(email: "bob@example.org").count).to eq(1)
    end

    it "counts no post that is not an address against an address" do
      4.times { email_invitation("bob") }

      expect(phone.response).to have_http_status(:unprocessable_content)
    end

    it "takes 20 posts an hour from one admin, email and link together" do
      10.times { phone.post "/admin/invitations/link" }
      10.times { |n| email_invitation("p#{n}@example.org") }
      ActionMailer::Base.deliveries.clear

      [ -> { email_invitation("last@example.org") }, -> { phone.post "/admin/invitations/link" } ].each do |post|
        expect { post.call }.not_to change(Invitation, :count)
        expect(phone.response).to have_http_status(:too_many_requests)
        expect(body).to include("Too many tries.")
      end
      expect(ActionMailer::Base.deliveries).to be_empty

      other = admin_phone(make_admin(email: "second@example.org"))
      expect { other.post "/admin/invitations/link" }.to change(Invitation, :count).by(1)
    end
  end

  describe "with mail off" do
    it "offers no address field, and refuses a posted one, storing and logging nothing" do
      phone.get "/admin/invitations/new"
      expect(page.css("input[name=email]")).to be_empty
      expect(body).to include(no_mail)
      expect(page.css("main button").map { |b| b.text.strip }).to eq([ "Make a link to send yourself" ])

      allow(Rails.logger).to receive(:info).and_call_original
      expect { email_invitation("bob@example.org") }.not_to change(Invitation, :count)
      expect(phone.response).to have_http_status(:unprocessable_content)
      expect(body).to include(no_mail)
      expect(Rails.logger).not_to have_received(:info).with(/bob@example\.org/)
      expect(ActionMailer::Base.deliveries).to be_empty
    end

    it "does not count refused posts against an address" do
      4.times { email_invitation("bob@example.org") }

      expect(phone.response).to have_http_status(:unprocessable_content)
    end
  end

  it "has both ways on the invite page when mail is on" do
    with_mail_on do
      phone.get "/admin/invitations/new"

      expect(page.at_css("main h1").text).to eq("Invite a host")
      expect(page.at_css("label[for=invitation-email]").text).to eq("Email address")
      expect(page.css("main button").map { |b| b.text.strip }).to eq([ "Email an invitation", "Make a link to send yourself" ])
    end
  end

  it "shows a made link once, with its QR code" do
    expect { phone.post "/admin/invitations/link" }.to change(Invitation, :count).by(1)
    expect(Invitation.last.email).to be_nil
    expect(redirect_path(phone)).to eq("/admin/invitations/link")

    follow
    link = page.at_css(".qr-card__link").text
    token = link[%r{\Ahttp://www\.example\.com/invitation\?token=(.+)\z}, 1]
    expect(Invitation.find_by_token(token)).to eq(Invitation.last)
    expect(page.at_css(".qr-card svg[role=img]")).to be_present
    expect(body).to include("It works once, for 14 days. It is shown only this time.")
    expect(phone.response.headers["Cache-Control"]).to eq("no-store")
    expect(page.at_css("meta[name=turbo-cache-control]")["content"]).to eq("no-cache")

    phone.get "/admin/invitations/link"
    expect(phone.response.body).not_to include(token)
    expect_list_with("A link is shown only once. Withdraw that invitation and make a new one.")
  end

  describe "the list" do
    it "says when there is none" do
      phone.get "/admin/invitations"

      expect(page.at_css("main h1").text).to eq("Invitations")
      expect(body).to include("No invitations yet.")
      expect(page.at_css("main a[href='/admin/invitations/new']").text.strip).to eq("Invite a host")
    end

    it "shows each state with its date, who sent it and what can be done, newest first" do
      travel_to Time.utc(2026, 12, 1, 12) do
        expired = invite(email: "old@example.org")
        used = invite(email: "used@example.org")
        used.accept!(make_account(email: "host@example.org"))
        travel 1.day
        invite.withdraw!
        travel 14.days
        pending_one = invite

        phone.get "/admin/invitations"

        expect(rows.map { |row| row.sub(/ (Withdraw|Delete)\z/, "") }).to eq([
          "Link Pending. Expires 30 Dec 2026. Sent by admin@example.org.",
          "Link Withdrawn 2 Dec 2026. Sent by admin@example.org.",
          "used@example.org Used 1 Dec 2026 by host@example.org. Sent by admin@example.org.",
          "old@example.org Expired 15 Dec 2026. Sent by admin@example.org."
        ])
        expect(rows.map { |row| row[/(Withdraw|Delete)\z/] }).to eq(%w[Withdraw Delete Delete Delete])
        expect(page.at_css("a[href='/admin/invitations/#{pending_one.id}/withdraw']")).to be_present
        expect(page.at_css("a[href='/admin/invitations/#{expired.id}/delete']")).to be_present
      end
    end

    it "deletes the records finished more than 30 days ago" do
      old = invite(email: "old@example.org")
      old.update_columns(revoked_at: 31.days.ago)

      phone.get "/admin/invitations"

      expect(body).not_to include("old@example.org")
      expect(Invitation.exists?(old.id)).to be(false)
    end
  end

  describe "withdrawing" do
    let!(:invitation) { invite(email: "bob@example.org") }

    it "asks first, then withdraws" do
      phone.get "/admin/invitations/#{invitation.id}/withdraw"
      expect(page.at_css("main h1").text).to eq("Withdraw this invitation?")
      expect(body).to include("Its link stops working.").and include("bob@example.org")
      expect(invitation.reload.state).to eq(:pending)

      phone.post "/admin/invitations/#{invitation.id}/withdraw"
      expect(redirect_path(phone)).to eq("/admin/invitations")
      expect(invitation.reload.state).to eq(:withdrawn)
    end

    it "says when it is no longer pending, and writes nothing" do
      invitation.accept!(make_account(email: "host@example.org"))

      [ -> { phone.get "/admin/invitations/#{invitation.id}/withdraw" }, -> { phone.post "/admin/invitations/#{invitation.id}/withdraw" } ].each do |request|
        expect { request.call }.not_to(change { invitation.reload.attributes })
        expect_list_with("That invitation is no longer pending.")
      end
    end

    it "is open to any admin" do
      other = admin_phone(make_admin(email: "second@example.org"))
      other.post "/admin/invitations/#{invitation.id}/withdraw"

      expect(invitation.reload.state).to eq(:withdrawn)
    end
  end

  describe "deleting" do
    let!(:invitation) { invite(email: "bob@example.org") }

    it "asks first, then deletes a finished record and takes no right away" do
      person = make_account(email: "host@example.org")
      invitation.accept!(person)

      phone.get "/admin/invitations/#{invitation.id}/delete"
      expect(page.at_css("main h1").text).to eq("Delete this record?")
      expect(body).to include("The address and the dates are removed. Nobody loses a right they already have.")

      phone.delete "/admin/invitations/#{invitation.id}"
      expect(redirect_path(phone)).to eq("/admin/invitations")
      expect(Invitation.exists?(invitation.id)).to be(false)
      expect(person.reload.host_right?).to be(true)
    end

    it "refuses a pending one" do
      [ -> { phone.get "/admin/invitations/#{invitation.id}/delete" }, -> { phone.delete "/admin/invitations/#{invitation.id}" } ].each do |request|
        expect { request.call }.not_to change(Invitation, :count)
        expect_list_with("Withdraw it before deleting it.")
      end
    end
  end

  it "answers a record that does not exist with the stranger response" do
    [ "999999", "abc" ].each do |id|
      phone.get "/admin/invitations/#{id}/withdraw"
      expect(phone.response).to have_http_status(:not_found), id
      phone.delete "/admin/invitations/#{id}"
      expect(phone.response).to have_http_status(:not_found), id
    end
  end
end
