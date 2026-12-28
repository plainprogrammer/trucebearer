require "rails_helper"

# Issue #120: the host page links to the host's own seat only for a browser that holds it.
RSpec.describe "The host page's way to the host's own seat", type: :request do
  let(:started) { Game.start!(host: host_account, power: "england") }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let(:sentence) do
    "Your seat isn't open here. If another browser or app has it, claim it there with this account, then check again. It then " \
      "opens wherever you are signed in, a shared screen included. Otherwise reissue your own seat from the Seats list: that " \
      "clears its saved orders for this phase. The new code may open in a different browser or app; to use it on this phone, " \
      "copy the link under the code into your browser."
  end

  # A phone that is signed in as the host account ("host") and holds a seat cookie from a seat link ("seat", token), in the order given.
  def phone(*links)
    open_session.tap do |session|
      links.each do |kind, token|
        if kind == "host"
          sign_in_session(host_account, session: session)
        else
          session.get "/games/#{id}/seat-link", params: { token: token }
        end
      end
    end
  end

  def host_page(session)
    session.get "/games/#{id}/host"
    expect(session.response).to have_http_status(:ok)
    Nokogiri::HTML5(session.response.body)
  end

  def own_seat_links(page) = page.css("a").select { |a| a.text.strip == "Your own seat" }

  def sentence_nodes(page) = page.css("main p").select { |p| p.text.squish == sentence }

  it "gives a browser with the host's own seat the link, and the link works" do
    session = phone([ "host" ], [ "seat", started.seat_token ])
    page = host_page(session)

    expect(own_seat_links(page).map { |a| a["href"] }).to eq([ "/games/#{id}" ])
    expect(sentence_nodes(page)).to be_empty

    session.get "/games/#{id}"
    expect(session.response).to have_http_status(:ok)
  end

  it "puts the link above the results, where the host finds it without scrolling past a turn" do
    game.open_phase.reveal!
    page = host_page(phone([ "host" ], [ "seat", started.seat_token ]))

    expect(page.css("main a[href='/games/#{id}'], section[data-results]").map(&:name)).to eq(%w[a section])
  end

  it "gives a browser signed in as the host but with no seat no link, and the sentence once" do
    page = host_page(phone([ "host" ]))

    expect(own_seat_links(page)).to be_empty
    expect(page.css("a[href='/games/#{id}']")).to be_empty
    expect(sentence_nodes(page).size).to eq(1)
    expect(sentence_nodes(page).first.css("a").map { |a| [ a.text, a["href"] ] }).to eq([ [ "check again", "/games/#{id}/host" ] ])
  end

  it "does the same for a browser whose seat cookie is another seat's, a junk one or a reissued one" do
    _france, france_token = game.take_seat!("france")
    junk = phone([ "host" ]).tap { |s| s.cookies["seat_#{id}"] = "junk" }
    other = phone([ "seat", france_token ], [ "host" ]) # seat first: a host browser's seat link asks to step in and saves nothing
    expect(other.cookies["seat_#{id}"]).to be_present
    old_phone = phone([ "host" ], [ "seat", started.seat_token ])
    game.reissue_seat!(game.host_seat)

    [ junk, other, old_phone ].each do |session|
      page = host_page(session)
      expect(own_seat_links(page)).to be_empty
      expect(sentence_nodes(page).size).to eq(1)
    end
  end

  it "says the same words to every browser that lacks the seat" do
    _france, france_token = game.take_seat!("france")
    bodies = [ phone([ "host" ]), phone([ "seat", france_token ], [ "host" ]) ].map do |session|
      host_page(session).css("main p").find { |p| p.text.include?("reissue your own seat") }.to_html
    end

    expect(bodies.uniq.size).to eq(1)
  end
end
