require "rails_helper"

# The optional display name, set on the account page and shown to its owner alone (spec 042 D1, AC-4.9 to AC-4.13).
RSpec.describe "The account name", type: :request do
  let(:account) { make_account }
  let(:browser) { sign_in_session(account).first }

  def page(browser) = Nokogiri::HTML5(browser.response.body)
  def name_field(browser) = page(browser).at_css("input[name=name]")

  it "sets the name, goes back to the account page, and shows it in the field and in a Signed in as line (AC-4.9)" do
    browser.patch "/account", params: { name: "Ann" }

    expect(redirect_path(browser)).to eq("/account")
    expect(account.reload.name).to eq("Ann")
    browser.get "/account"
    expect(name_field(browser)["value"]).to eq("Ann")
    expect(page(browser).at_css("main p").text).to include("Signed in as Ann (ann@example.org)")
  end

  it "shows a labelled optional field, up to 40 characters, that the sign-in itself never asks for (AC-4.9, AC-4.13)" do
    browser.get "/account"
    field = name_field(browser)

    expect(field["maxlength"]).to eq("40")
    expect(page(browser).at_css("label[for='#{field['id']}']").text).to include("optional")
    expect(page(browser).at_css("main p").text).to include("Signed in as ann@example.org")
  end

  it "clears the name for a blank, whitespace-only or invisible-only value, and for what is not text (AC-4.10, AC-4.11)" do
    account.update!(name: "Ann")
    [ "", "   ", "\u200B", "\u200D", [ "x" ], { "a" => "b" } ].each do |blank|
      account.update!(name: "Ann")
      browser.patch "/account", params: { name: blank }

      expect(redirect_path(browser)).to eq("/account"), blank.inspect
      expect(account.reload.name).to be_nil, blank.inspect
    end
  end

  it "cleans the name as a game's name is cleaned (AC-4.10)" do
    browser.patch "/account", params: { name: "  Friday\t\nnight   group  " }

    expect(account.reload.name).to eq("Friday night group")
  end

  it "refuses a name over 40 characters with 422, one message, the cleaned name cut to 40 in the field, and stores nothing (AC-4.10)" do
    account.update!(name: "Ann")
    browser.patch "/account", params: { name: "x" * 41 }

    expect(browser.response).to have_http_status(:unprocessable_content)
    expect(page(browser).css("[role=alert]").map(&:text)).to eq([ "Keep the name to 40 characters or fewer." ])
    expect(name_field(browser)["value"]).to eq("x" * 40)
    expect(account.reload.name).to eq("Ann")
  end

  it "accepts exactly 40 characters, counted after cleaning" do
    browser.patch "/account", params: { name: "  #{'é' * 40}  " }

    expect(account.reload.name).to eq("é" * 40)
  end

  it "draws markup as the characters typed, and holds no script in main (AC-4.11)" do
    browser.patch "/account", params: { name: "<script>alert(1)</script>" }
    browser.get "/account"

    expect(page(browser).css("main script")).to be_empty
    expect(name_field(browser)["value"]).to eq("<script>alert(1)</script>")
    expect(page(browser).at_css("main p").text).to include("<script>alert(1)</script>")
    expect(browser.response.body).to include("&lt;script&gt;")
  end

  it "draws the account views with none of the markup-trusting helpers (AC-4.11)" do
    %w[app/views/accounts/show.html.erb app/views/passkeys/new.html.erb app/views/passkeys/remove.html.erb].each do |path|
      source = File.read(Rails.root.join(path)).gsub(/<%#.*?%>/m, "")
      expect(source).not_to match(/\b(?:raw|html_safe|sanitize|simple_format|safe_join)\b|<%==/), path
    end
  end

  it "needs a signed-in account, stores nothing, and sets only the session's own account (AC-4.12)" do
    other = make_account(email: "bob@example.org")
    signed_out = open_session
    signed_out.patch "/account", params: { name: "Mallory" }
    expect(redirect_path(signed_out)).to eq("/sign-in")

    browser.patch "/account", params: { name: "Ann", account_id: other.id, id: other.id, email: "evil@example.org" }
    expect(account.reload.name).to eq("Ann")
    expect(account.email).to eq("ann@example.org")
    expect(other.reload.name).to be_nil
    expect(Account.pluck(:name)).to contain_exactly("Ann", nil)
  end

  describe "where the name is not shown (AC-4.13)" do
    around { |example| with_passphrase { example.run } }

    it "keeps it out of the title, the header link, every game page, the email and the app's own log lines" do
      account.update!(name: "Quartzname")
      lines = []
      allow(Rails.logger).to receive(:info) { |line| lines << line.to_s }
      allow(Rails.logger).to receive(:warn) { |line| lines << line.to_s }

      browser.get "/account"
      expect(page(browser).at_css("title").text).not_to include("Quartzname")
      browser.get "/"
      expect(page(browser).at_css("header a.app-header__link").text).to eq("Account")

      created = create_game(power: "england")
      id = created.game.public_id
      mine = open_session
      mine.cookies["account_session"] = browser.cookies["account_session"]
      %w[host seat].each { |kind| mine.cookies["#{kind}_#{id}"] = created.session.cookies["#{kind}_#{id}"] }
      [ "/", "/games/#{id}", "/games/#{id}/host", "/games/#{id}/phases/1/orders", "/about", "/join" ].each do |path|
        mine.get path
        expect(mine.response.body).not_to include("Quartzname"), path
      end

      ActionMailer::Base.deliveries.clear
      with_mail_on { open_session.post "/sign-in/email", params: { email: account.email } }
      expect(ActionMailer::Base.deliveries.last.to_s).not_to include("Quartzname")
      expect(lines.join("\n")).not_to include("Quartzname")
    end
  end
end
