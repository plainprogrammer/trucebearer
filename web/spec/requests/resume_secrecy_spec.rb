require "rails_helper"
require_relative "../support/results_fixtures"

# Spec 028 Story 3: a browser's home page names its own games and nothing about any other (D2, D8).
RSpec.describe "What the home page shows each browser", type: :request do
  include ResultsFixtures

  # Three games, each with its own powers, its own start day and its own phase title, so a leak of any one of them can be seen.
  # Spec 121: each game has a name of its own, so a name that leaks can be told from the others.
  let!(:a) { Game.start!(host: host_account, power: "england", name: "Alder table") }
  let!(:b) { Game.start!(host: host_account, power: "france", name: "Birch table") }
  let!(:c) { Game.start!(host: make_account(email: "cedar-host@example.org"), power: "germany", name: "Cedar table") } # its own host: the others' host is not C's
  let(:games) { { a: a.game, b: b.game, c: c.game } }

  before do
    a.game.update_columns(created_at: Time.utc(2026, 3, 3, 12))
    b.game.update_columns(created_at: Time.utc(2026, 4, 4, 12))
    c.game.update_columns(created_at: Time.utc(2026, 5, 5, 12))
    b.game.edit_position!(1, { "action" => "date_set", "to_season" => "fall", "to_year" => 1902 })
    c.game.edit_position!(1, { "action" => "date_set", "to_season" => "spring", "to_year" => 1903 })
  end

  # A phone that holds the seats of the given games (game, "seat", token) and is signed in as the host account of a game (game, "host").
  def phone(*links)
    open_session.tap do |session|
      links.each do |game, kind, token|
        if kind == "host"
          sign_in_session(game.host_account, session: session)
        else
          session.get "/games/#{game.public_id}/#{kind}-link", params: { token: token }
        end
      end
    end
  end

  def hrefs(phone) = Nokogiri::HTML5(phone.response.body).css("a.game-card").map { |card| card["href"] }

  # The SQL the block ran against the three tables the home page may read (the games, the seats, the phases).
  def game_queries
    queries = []
    counter = ->(*, payload) { queries << payload[:sql] if payload[:name] != "SCHEMA" && payload[:sql].match?(/FROM "(?:games|seats|phases)"/) }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { yield }
    queries
  end

  # A cookie's value as a browser puts it in a Cookie header: escaped, because a signed value can hold a "+".
  def header_pair(name, session) = "#{name}=#{Rack::Utils.escape(session.cookies[name])}"

  # The raw text of a signed cookie value, as the app would have written it.
  def signed(name, value)
    request = ActionDispatch::Request.new(Rails.application.env_config.dup)
    request.cookie_jar.signed[name] = value
    request.cookie_jar[name]
  end

  it "lists exactly a browser's own games and nothing of the others (AC-3.1, AC-3.2)" do
    only_a = phone([ a.game, "seat", a.seat_token ])
    # B's seat and C's seat, signed in as C's host: C is the host's card, B's is not (the account's own games join the list in phase 5
    # of spec 043, so the host-only card to the host page comes back there).
    b_and_c = phone([ b.game, "seat", b.seat_token ], [ c.game, "seat", c.seat_token ], [ c.game, "host" ])
    nobody = open_session
    junk = open_session.tap { |s| games.each_value { |g| %w[host seat].each { |kind| s.cookies["#{kind}_#{g.public_id}"] = "junk" } } }
    [ only_a, b_and_c, nobody, junk ].each { |s| s.get "/" }

    expect(hrefs(only_a)).to eq([ "/games/#{a.game.public_id}" ])
    expect(hrefs(b_and_c)).to eq([ "/games/#{c.game.public_id}", "/games/#{b.game.public_id}" ])
    expect(hrefs(nobody)).to be_empty
    expect(hrefs(junk)).to be_empty

    others = lambda do |phone, hidden|
      body = phone.response.body
      hidden.flat_map { |g| [ g.public_id, g.join_code, g.name, g.created_at.strftime("%-d %b %Y"), g.current_phase.title ] }.each do |text|
        expect(body).not_to include(text)
      end
    end
    # And each page holds the names of exactly its own games' cards (spec 121 AC-4.1), read from the raw body, not only the cards.
    named = ->(phone) { games.values.select { |g| phone.response.body.include?(g.name) }.map(&:name) }
    expect(named.call(only_a)).to eq([ "Alder table" ])
    expect(named.call(b_and_c)).to match_array([ "Birch table", "Cedar table" ])
    expect(named.call(nobody)).to be_empty
    expect(named.call(junk)).to be_empty
    others.call(only_a, [ b.game, c.game ])
    others.call(b_and_c, [ a.game ])
    others.call(nobody, games.values)
    others.call(junk, games.values)
    [ only_a, b_and_c, nobody, junk ].each do |s|
      games.each_value { |g| expect(s.response.body).not_to include(g.join_code) } # no join code at all
    end
    expect(only_a.response.body).not_to match(/France|Germany/) # A is England's game
    expect(b_and_c.response.body).not_to include("England")
    expect(nobody.response.body).not_to match(/England|France|Germany/)
    expect(junk.response.body).not_to match(/England|France|Germany/)
  end

  # The cookies that must not verify, each as a way to give a fresh phone one of them for game A (spec 028 AC-3.3, spec 121 AC-4.2).
  def bad_cookie_sets
    id_a = a.game.public_id
    id_b = b.game.public_id
    {
      "B's raw seat value under A's name (fails at the signature)" => ->(s) { s.cookies["seat_#{id_a}"] = phone([ b.game, "seat", b.seat_token ]).cookies["seat_#{id_b}"] },
      "a value signed under A's name that holds B's seat token (fails at the digest)" => ->(s) { s.cookies["seat_#{id_a}"] = signed("seat_#{id_a}", b.seat_token) },
      "a host cookie that holds A's seat token" => ->(s) { s.cookies["host_#{id_a}"] = signed("host_#{id_a}", a.seat_token) },
      "an unsigned value" => ->(s) { s.cookies["seat_#{id_a}"] = a.seat_token },
      "a tampered signed value" => ->(s) { s.cookies["seat_#{id_a}"] = signed("seat_#{id_a}", a.seat_token).sub(/.\z/) { |ch| ch == "a" ? "b" : "a" } },
      "a game that does not exist" => ->(s) { s.cookies["seat_zzzzzzzzzzzz"] = signed("seat_zzzzzzzzzzzz", a.seat_token) },
      "a junk value" => ->(s) { %w[host seat].each { |kind| s.cookies["#{kind}_#{id_a}"] = "junk" } }
    }
  end

  it "lists no game for a cookie that does not verify (AC-3.3)" do
    id_a = a.game.public_id
    sets = bad_cookie_sets
    sets.each do |label, build|
      session = open_session.tap(&build)
      session.get "/"

      expect(session.response).to have_http_status(:ok), label
      expect(hrefs(session)).to be_empty, label
    end

    control = open_session.tap { |s| s.cookies["seat_#{id_a}"] = signed("seat_#{id_a}", a.seat_token) }
    control.get "/"
    expect(hrefs(control)).to eq([ "/games/#{id_a}" ]), "the helper must produce a cookie the app accepts"
  end

  it "shows no game's name for a cookie that does not verify, on the home page, the stranger page or the host page (spec 121 AC-4.2)" do
    id_a = a.game.public_id
    reissued = phone([ a.game, "seat", a.seat_token ])
    a.game.reissue_seat!(a.game.seat_for(a.seat_token)) # the cookie reissued is now the old token's
    sets = bad_cookie_sets.merge("a seat cookie whose seat was reissued" => ->(s) { s.cookies["seat_#{id_a}"] = reissued.cookies["seat_#{id_a}"] })
    sets.each do |label, build|
      session = open_session.tap(&build)
      [ "/", "/games/#{id_a}", "/games/#{id_a}/host" ].each do |path|
        session.get path
        games.each_value { |g| expect(session.response.body).not_to include(g.name), "#{label} on #{path}" }
      end
    end
  end

  it "answers junk for an existing game, junk for a missing one and no cookie with the same page (AC-3.4)" do
    normalize = ->(session, id) { comparable(session.response, id).tap { |r| r[1] = r[1].gsub(/(name="csrf-token" content=")[^"]*/, '\1TOKEN') } }
    existing = junk_session(a.game.public_id)
    missing = junk_session(GameFlow::MISSING_ID)
    none = open_session
    [ existing, missing, none ].each { |s| s.get "/" }

    expect(normalize.call(existing, a.game.public_id)).to eq(normalize.call(none, a.game.public_id))
    expect(normalize.call(missing, GameFlow::MISSING_ID)).to eq(normalize.call(none, GameFlow::MISSING_ID))
  end

  it "ignores names that are not game cookies, and looks up no game for them (AC-3.5)" do
    id = a.game.public_id
    token = Rack::Utils.escape(phone([ a.game, "seat", a.seat_token ]).cookies["seat_#{id}"])
    names = [ "seat_short", "host_#{'a' * 13}", "seat_#{id}x", "step_in_#{id}", "seat_#{id}.x", "seat_#{id}/x", "other_#{id}" ]
    session = open_session
    queries = game_queries { session.get "/", headers: { "HTTP_COOKIE" => names.map { |name| "#{name}=#{token}" }.join("; ") } }

    expect(session.response).to have_http_status(:ok)
    expect(hrefs(session)).to be_empty
    expect(queries).to be_empty, "a name that is not a public id's shape must not cause a lookup"
  end

  it "examines the first 40 ids in request order and no more (AC-3.6)" do
    id = a.game.public_id
    mine = header_pair("seat_#{id}", phone([ a.game, "seat", a.seat_token ]))
    filler = ->(count, from = 0) { Array.new(count) { |i| "seat_#{format('%012d', from + i)}=junk" } } # distinct ids
    session = open_session
    session.get "/", headers: { "HTTP_COOKIE" => (filler.call(40) + [ mine ] + filler.call(19, 40)).join("; ") } # 60 ids, mine the 41st

    expect(session.response).to have_http_status(:ok)
    expect(hrefs(session)).to be_empty

    session.get "/", headers: { "HTTP_COOKIE" => (filler.call(39) + [ mine ] + filler.call(20, 39)).join("; ") } # mine the 40th
    expect(hrefs(session)).to eq([ "/games/#{id}" ])
  end

  it "makes at most three queries on games, seats and phases, whatever the cookies (AC-3.7)" do
    mine = [ a, b, c ].map { |started| header_pair("seat_#{started.game.public_id}", phone([ started.game, "seat", started.seat_token ])) }
    filler = Array.new(57) { |i| "seat_#{format('%012d', i)}=junk" }
    over = Game.start!(host: host_account, power: "turkey", name: "Dune table") # a game that is over holds the same limit (spec 046 AC-7.6)
    reveal_position!(over.game, units: [], orders: [], season: "fall", phase: "retreat",
                                ownership: RulesEngine.supply_centers.first(RulesEngine.victory_centers).to_h { |center| [ center.to_sym, :turkey ] })
    mine << header_pair("seat_#{over.game.public_id}", phone([ over.game, "seat", over.seat_token ]))
    [ [], mine.first(1), mine + filler, [ mine.last ] ].each do |cookies|
      session = open_session
      queries = game_queries { session.get "/", headers: { "HTTP_COOKIE" => cookies.join("; ") } }

      expect(queries.size).to be <= 3, queries.join("\n")
    end
  end

  it "stops listing a seat when the host reissues it, and lists it again for the new phone (AC-3.8)" do
    old_phone = phone([ b.game, "seat", b.seat_token ])
    old_phone.get "/"
    expect(hrefs(old_phone)).to eq([ "/games/#{b.game.public_id}" ])

    token = b.game.reissue_seat!(b.game.seat_for(b.seat_token))
    old_phone.get "/"
    expect(hrefs(old_phone)).to be_empty

    new_phone = phone([ b.game, "seat", token ])
    new_phone.get "/"
    expect(hrefs(new_phone)).to eq([ "/games/#{b.game.public_id}" ])
  end

  it "classifies GET / as showing no order, and says why (AC-3.11)" do
    entry = SecrecyRoutes::APP["GET /"]

    expect(entry).to include(shows: :none, revealed: :none)
    expect(entry[:why]).to include("cookies").and include("never an order").and include("name")
    expect(SecrecyRoutes::APP["GET /games/:public_id/host"]).to include(shows: :none)
    expect(SecrecyRoutes::APP["GET /games/:public_id/host"][:why]).to include("name")
    expect(SecrecyRoutes::APP["POST /games"][:why]).to include("name")
  end

  it "keeps the home page free of any order, count or submitted state (AC-3.12)" do
    scanned = %w[app/controllers/concerns/resumable_games.rb app/views/home/_game_card.html.erb app/views/home/index.html.erb
                 app/helpers/game_cards_helper.rb]
    source = scanned.map { |path| File.read(Rails.root.join(path)) }.join("\n")

    %w[saved_orders SavedOrder Submission submitted? ordered_count orders_for].each do |word|
      expect(source).not_to include(word), "#{word} must not appear in the home page's source"
    end
  end
end
