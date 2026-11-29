require "rails_helper"

# Spec 051 Story 5: the link to the About page is on every page the layout draws, in one place, after main and before the action area.
RSpec.describe "The footer link", type: :request do
  around { |example| with_passphrase { example.run } }

  def expect_footer(response, label)
    page = Nokogiri::HTML5(response.body)
    footers = page.css("footer.app-footer")

    expect(footers.size).to eq(1), "#{label}: #{footers.size} footers"
    links = footers.first.css("a")
    expect(links.map { |a| [ a.text.strip, a["href"] ] }).to eq([ [ "About this instance", "/about" ] ]), label
    main = page.at_css("main")
    expect(main.next_element).to eq(footers.first), "#{label}: the footer does not follow main"
    actions = page.at_css(".app-actions")
    expect(footers.first.next_element).to eq(actions), "#{label}: the footer is not before the action area" if actions
  end

  it "is on the home page, the forms, the style guide and the About page itself (AC-5.1)" do
    %w[/ /games/new /join /styleguide /about].each do |path|
      get path
      expect(response).to have_http_status(:ok)
      expect_footer(response, path)
    end
  end

  it "is on a seat page, the host page and the stranger response (AC-5.1, AC-5.2)" do
    created = create_game
    id = created.game.public_id

    created.session.get "/games/#{id}"
    expect_footer(created.session.response, "seat page")
    created.session.get "/games/#{id}/host"
    expect_footer(created.session.response, "host page")
    open_session.tap do |session|
      session.get "/games/#{id}"
      expect_footer(session.response, "stranger")
    end
  end

  it "is on every page the invariance sweep requests that the layout draws (AC-5.1)" do
    created = create_game
    game = created.game
    context = SecrecyRoutes::Context.new(id: game.public_id, code: game.join_code, host_token: created.host_token, france_token: "unused")
    checked = 0

    SecrecyRoutes.sweeps(context).each do |label, sweep|
      created.session.get sweep[:path]
      next unless created.session.response.body.include?('<body class="app">')

      expect_footer(created.session.response, "#{label} #{sweep[:path]}")
      checked += 1
    end

    expect(checked).to be >= 12
  end

  it "is on the refusal that POST /games gives when games are turned off (AC-5.1)" do
    original = ENV["TRUCEBEARER_PASSPHRASE"]
    ENV["TRUCEBEARER_PASSPHRASE"] = nil # no passphrase set: creating a game is refused with a 403 drawn by the layout
    post "/games", params: { passphrase: "anything", power: "england" }

    expect(response).to have_http_status(:forbidden)
    expect_footer(response, "the refusal")
  ensure
    ENV["TRUCEBEARER_PASSPHRASE"] = original
  end

  it "is on the results pages of a revealed phase (AC-5.1)" do
    created = create_game
    id = created.game.public_id
    created.game.current_phase.update_columns(adjudication: RulesEngine.adjudicate(RulesEngine.starting_position, []), revealed_at: Time.current)
    created.game.phases.create!(number: 2, position: RulesEngine.starting_position)

    [ "/games/#{id}/phases/1/results", "/games/#{id}/host/phases/1/results", "/games/#{id}/host" ].each do |path|
      created.session.get path
      expect(created.session.response).to have_http_status(:ok)
      expect_footer(created.session.response, path)
    end
  end

  it "is on `/` and `/about` under any setting of the About page's variables (AC-5.4)" do
    [ {}, { "TRUCEBEARER_VERSION" => "0.3.1", "TRUCEBEARER_COMMIT" => "a" * 40, "TRUCEBEARER_MODIFICATIONS" => "x" },
      { "TRUCEBEARER_SOURCE_URL" => "nope", "TRUCEBEARER_MODIFIED_ON" => "x" } ].each do |env|
      allow(InstanceInfo).to receive(:current).and_return(InstanceInfo.build(env))
      [ "/", "/about" ].each do |path|
        get path
        expect_footer(response, "#{path} with #{env.keys.inspect}")
      end
    end
  end

  it "is rendered once in the layout, after main and before the action area, outside every condition (AC-5.3)" do
    lines = Rails.root.join("app/views/layouts/application.html.erb").read.lines
    index = lines.index { |line| line.include?("shared/footer") }

    expect(lines.grep(/shared\/footer/).size).to eq(1)
    expect(lines[index]).not_to match(/<%-?\s*(?:if|unless)\b/)
    expect(lines[0...index].grep(/<\/main>/).size).to eq(1)
    expect(lines[index..].grep(/content_for\?\(:actions\)/).size).to eq(1)
    # Every ERB block that opens before the footer line is closed before it: the depth there is zero.
    opens = /<%-?\s*(?:if|unless|case|begin)\b|<%[^%]*\sdo\b[^%]*%>/
    depth = lines[0...index].sum { |line| line.scan(opens).size - line.scan(/<%-?\s*end\b/).size }
    expect(depth).to eq(0)
    expect(Rails.root.join("app/views/shared/_footer.html.erb").read).not_to match(/ENV|InstanceInfo|\bif\b/)
  end
end
