require "rails_helper"

# A native shell's page has no header of its own: the native bar already shows the title and Back and carries the one button to
# sign in or to the account (docs/design-system.md, "Stylesheet rules", the frame inside a native shell). A browser's page does
# not change.
RSpec.describe "The native header", type: :request do
  around { |example| with_passphrase { example.run } }

  def page = Nokogiri::HTML5(response.body)
  def native(agent) = { "User-Agent" => agent }
  def buttons(doc = page) = doc.css("main a.button").map { |a| [ a.text.strip, a["href"], a["class"] ] }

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

  it "keeps a page's own title, on a game page too" do
    created = create_game
    [ "/about", "/games/#{created.game.public_id}" ].each do |path|
      created.session.get path
      plain = Nokogiri::HTML5(created.session.response.body).at_css("title").text
      created.session.get path, headers: native(NativeAgents::IOS)
      shell = Nokogiri::HTML5(created.session.response.body)

      expect(shell.at_css("title").text).to eq(plain), path
      expect(shell.css("body > header")).to be_empty
      expect(shell.css("footer a").map { |a| a.text.strip }).to eq([ "About this instance" ])
    end
  end

  [ [ "no user agent", nil ], [ "a browser", NativeAgents::CHROME ], [ "a browser that only says Native", NativeAgents::LOOKALIKE ] ].each do |name, agent|
    it "keeps the header for #{name}" do
      get "/", headers: { "User-Agent" => agent }

      expect(page.css("body > header.app-header").size).to eq(1)
      expect(page.at_css("header a.app-header__link").text.strip).to eq("Sign in")
    end
  end

  it "passes the browser check for a current shell and turns away a web view below the floor, as for a browser" do
    [ NativeAgents::IOS, NativeAgents::ANDROID, NativeAgents::LEGACY ].each do |agent|
      get "/", headers: native(agent)
      expect(response).to have_http_status(:ok)
    end
    [ NativeAgents::OLD_IOS, NativeAgents::OLD_ANDROID, NativeAgents::OLD_CHROME ].each do |agent|
      get "/", headers: native(agent)
      expect(response).to have_http_status(:not_acceptable)
    end
  end

  it "still shows a notice inside main on a native page" do
    created = create_game
    created.game.take_seat!("france")
    host = created.session
    host.get "/games/#{created.game.public_id}/host/seats/france/qr", headers: native(NativeAgents::IOS)
    host.follow_redirect!(headers: native(NativeAgents::IOS))
    shell = Nokogiri::HTML5(host.response.body)

    expect(shell.at_css("main p[role=status]").text).to include("shown once")
    expect(shell.css("body > header")).to be_empty
  end

  describe "the home page" do
    # The native bar carries the one Account button, so the page adds no Account or Sign in row of its own
    # (docs/behavior/access.md, "Accounts and signing in", where sign-in is reached).
    it "has only the two buttons for a signed-out shell, and leaves the lost-seat note last" do
      get "/", headers: native(NativeAgents::IOS)

      expect(buttons).to eq([
        [ "Sign in to host a game", "/games/new", "button" ],
        [ "Join a game", "/join", "button button--secondary" ]
      ])
      expect(page.css("main a[href='/account']")).to be_empty
      expect(page.css("main > .stack > :last-child").last.text).to include("Lost your seat?")
    end

    it "has only the two buttons for a signed-in shell" do
      shell, = sign_in_session(make_account)
      shell.get "/", headers: native(NativeAgents::IOS)
      doc = Nokogiri::HTML5(shell.response.body)

      expect(buttons(doc)).to eq([
        [ "Create a game", "/games/new", "button" ],
        [ "Join a game", "/join", "button button--secondary" ]
      ])
      expect(doc.css("main a[href='/account']")).to be_empty
    end

    it "gives a browser the same two buttons, and its header keeps the link" do
      get "/", headers: native(NativeAgents::CHROME)
      expect(buttons.map(&:first)).to eq([ "Sign in to host a game", "Join a game" ])
      expect(page.css("body > header a.app-header__link").map { |a| [ a.text.strip, a["href"] ] }).to eq([ [ "Sign in", "/sign-in" ] ])

      member, = sign_in_session(make_account)
      member.get "/", headers: native(NativeAgents::CHROME)
      link = Nokogiri::HTML5(member.response.body).css("body > header a.app-header__link")
      expect(link.map { |a| [ a.text.strip, a["href"] ] }).to eq([ [ "Account", "/account" ] ])
    end

    it "has no Account or Sign in link on the join and about pages for a shell" do
      %w[/join /about].each do |path|
        get path, headers: native(NativeAgents::IOS)
        expect(page.css("main a[href='/account'], main a.button--secondary[href='/sign-in']")).to be_empty, path
      end
    end
  end

  describe "native equals browser, minus the header, on an instance that names the app" do
    # Where an instance names no app, a shell is shown one sentence in place of each passkey control (passkey_offer_in_shell_spec).
    around { |example| with_env({ "TRUCEBEARER_IOS_APP_ID" => "ABCDE12345.app.trucebearer.ios" }) { example.run } }

    def strip(html)
      doc = Nokogiri::HTML5(html)
      doc.css("body > header.app-header").each(&:remove)
      doc.to_html.gsub(/\s+/, " ")
    end

    paths = %w[/ /join /sign-in /about /styleguide]

    it "differs only by the header element, signed out" do
      paths.each do |path|
        get path, headers: native(NativeAgents::CHROME)
        plain = response.body
        get path, headers: native(NativeAgents::IOS)

        expect(strip(response.body)).to eq(strip(plain)), path
      end
    end

    it "differs only by the header, signed in and on the game pages" do
      member, = sign_in_session(make_account)
      %w[/ /account].each do |path|
        member.get path, headers: native(NativeAgents::CHROME)
        plain = member.response.body
        member.get path, headers: native(NativeAgents::IOS)

        expect(strip(member.response.body)).to eq(strip(plain)), path
      end

      created = create_game
      host = created.session
      [ "/games/#{created.game.public_id}", "/games/#{created.game.public_id}/host" ].each do |path|
        host.get path, headers: native(NativeAgents::CHROME)
        plain = host.response.body
        host.get path, headers: native(NativeAgents::IOS)

        expect(strip(host.response.body)).to eq(strip(plain)), path
      end
    end

    it "carries the same Cache-Control for both variants, and never public" do
      paths.each do |path|
        get path, headers: native(NativeAgents::CHROME)
        plain = response.headers["Cache-Control"]
        get path, headers: native(NativeAgents::IOS)

        expect(response.headers["Cache-Control"]).to eq(plain), path
        expect(plain).not_to include("public")
      end
    end

    it "gives each request its own variant, in either order" do
      get "/", headers: native(NativeAgents::IOS)
      expect(page.css("header.app-header")).to be_empty
      get "/", headers: native(NativeAgents::CHROME)
      expect(page.css("header.app-header").size).to eq(1)
      get "/", headers: native(NativeAgents::IOS)
      expect(page.css("header.app-header")).to be_empty
    end
  end

  describe "the layout source" do
    let(:source) { Rails.root.join("app/views/layouts/application.html.erb").read }

    # One check, run on the real layout and on mutated copies, so a guard that cannot fail would show.
    def conditionals(text) = text.scan(/(?:hotwire|turbo)_native_app\?/).size
    def wrapped(text) = text[/<%\s*unless (?:hotwire|turbo)_native_app\?\s*%>\n(.*?)<%\s*end\s*%>/m, 1]

    def only_the_header?(text)
      block = wrapped(text)
      conditionals(text) == 1 && block.present? && block.strip.start_with?('<header class="app-header">') &&
        block.strip.end_with?("</header>") && block.scan("<header").size == 1
    end

    it "has one native conditional, and it wraps only the header element" do
      expect(only_the_header?(source)).to be(true)
    end

    it "keeps the flash lines and the banner inside main, outside the conditional" do
      main = source[%r{<main.*?</main>}m]

      expect(main).to include("flash[:banner]", "flash[:notice]")
      expect(main).not_to match(/native_app\?/)
    end

    it "would catch a second conditional, an alias, or a wider block" do
      expect(only_the_header?(source + "<%= turbo_native_app? %>")).to be(false)
      expect(only_the_header?(source.sub("</header>\n    <% end %>", "</header>\n    <main></main>\n    <% end %>"))).to be(false)
    end
  end
end
