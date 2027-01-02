require "rails_helper"
require "tmpdir"
require_relative "../support/rules_helpers"
require_relative "../support/results_fixtures"

# The one history page every seat and the host can open, its timeline of revealed phases, the event log under
# each phase, who sees what, and that it reads the game with a fixed number of queries.
RSpec.describe "The game history page", type: :request do
  include RulesHelpers
  include ResultsFixtures
  include ActiveSupport::Testing::TimeHelpers

  let(:created) { create_game(power: "england", name: "The Long Quiet War") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:host) { created.session }
  let!(:france_and_token) { game.take_seat!("france") }
  let(:france) { france_and_token.first }
  let!(:germany_and_token) { game.take_seat!("germany") }
  let(:germany_phone) { open_session.tap { |phone| phone.get "/games/#{id}/seat-link", params: { token: germany_and_token.last } } }
  let(:instant) { Time.utc(2026, 12, 1, 12, 0, 0) }
  let(:board_change) { { "action" => "owner_set", "center" => "bel", "to" => "germany" } }
  let(:centers) { RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym) }

  def page(session = host) = Nokogiri::HTML5(session.response.body)

  def phase(number) = game.phases.find_by(number: number)

  def history(session)
    session.get "/games/#{id}/history"
    expect(session.response).to have_http_status(:ok)
    page(session)
  end

  def timeline_texts(doc) = doc.css("[data-timeline] > li > a.list__row").map { |row| row.text.squish }

  def log_texts(node) = node.css("[data-event-log] > li").map { |row| reading_text(row) }

  def reveal_at(time, number) = travel_to(time) { phase(number).reveal! }

  # One step-in, one reissue and one board change in the open phase, at one frozen instant.
  def make_events!(number, time: instant, change: board_change)
    travel_to(time) do
      StepIn.record!(phase: phase(number), seat: france)
      game.reissue_seat!(france)
      game.edit_position!(number, change)
    end
  end

  describe "the timeline" do
    it "lists the revealed phases newest first, each with 'revealed' and a time and a link to its results page, and not the open one" do
      reveal_at(instant, 1)
      reveal_at(instant + 1.hour, 2)
      doc = history(germany_phone)

      expect(doc.at_css("h1").text).to eq("Game history")
      expect(timeline_texts(doc)).to eq([ "Fall 1901 · Movement revealed 1:00 PM UTC", "Spring 1901 · Movement revealed 12:00 PM UTC" ])
      expect(doc.css("[data-timeline] > li > a.list__row").map { |link| link["href"] }).to eq([ "/games/#{id}/phases/2/results", "/games/#{id}/phases/1/results" ])
      expect(doc.css("[data-timeline] time").map { |time| time["datetime"] }).to eq([ "2026-12-01T13:00:00Z", "2026-12-01T12:00:00Z" ])
      expect(doc.css("[data-timeline] > li").size).to eq(2)
      expect(doc.at_css("[data-history]")).not_to be_nil
      germany_phone.get doc.css("[data-timeline] a").first["href"]
      expect(germany_phone.response).to have_http_status(:ok)
    end

    it "is an ordered list that holds the phases and nothing about the game's name, a step-in bar or an order" do
      reveal_at(instant, 1)
      doc = history(germany_phone)

      expect(doc.at_css("ol[data-timeline]")).not_to be_nil
      expect(germany_phone.response.body).not_to include("The Long Quiet War")
      history(host)
      expect(host.response.body).not_to include("The Long Quiet War")
    end

    it "sends the host to the host's results pages and a seat to its own, and a browser with both cookies gets the host's view" do
      reveal_at(instant, 1)
      reveal_at(instant + 1.hour, 2)

      expect(host.cookies["seat_#{id}"]).to be_present # the host's own seat
      expect(host.cookies["host_#{id}"]).to be_nil # the host is the signed-in account, not a cookie
      expect(host.cookies["account_session"]).to be_present
      hosts_links = history(host).css("[data-timeline] > li > a.list__row").map { |link| link["href"] }
      expect(hosts_links).to eq([ "/games/#{id}/host/phases/2/results", "/games/#{id}/host/phases/1/results" ])
      seats_links = history(germany_phone).css("[data-timeline] > li > a.list__row").map { |link| link["href"] }
      expect(seats_links).to eq([ "/games/#{id}/phases/2/results", "/games/#{id}/phases/1/results" ])
      host.get hosts_links.first
      expect(host.response).to have_http_status(:ok)
    end

    it "says 'No phase has been revealed yet.' with no timeline when nothing has happened, to the host and to a seat" do
      [ host, germany_phone ].each do |viewer|
        doc = history(viewer)

        expect(doc.css("p").map { |paragraph| paragraph.text.squish }).to include("No phase has been revealed yet.")
        expect(doc.at_css("[data-timeline]")).to be_nil
      end
    end

    it "gives the host the reopening's row and not the sentence, and a seat the sentence, once the only phase was revealed and reopened" do
      reveal_at(instant, 1)
      travel_to(instant + 1.minute) { game.reopen_latest!(1) }

      host_doc = history(host)
      expect(host_doc.text).not_to include("No phase has been revealed yet.")
      expect(log_texts(host_doc.at_css("[data-open-block]")).join).to include("reopened")
      expect(host_doc.at_css("[data-timeline]")).to be_nil
      seat_doc = history(germany_phone)
      expect(seat_doc.text).to include("No phase has been revealed yet.")
      expect(seat_doc.at_css("[data-timeline]")).to be_nil
      expect(seat_doc.at_css("[data-event-log]")).to be_nil
    end

    it "keeps a reopened phase out of the timeline until it is revealed again, and then lists it once" do
      reveal_at(instant, 1)
      travel_to(instant + 1.minute) { game.reopen_latest!(1) }
      expect(timeline_texts(history(germany_phone))).to be_empty
      expect(timeline_texts(history(host))).to be_empty

      reveal_at(instant + 2.minutes, 1)

      expect(timeline_texts(history(germany_phone))).to eq([ "Spring 1901 · Movement revealed 12:02 PM UTC" ])
      expect(timeline_texts(history(host))).to eq([ "Spring 1901 · Movement revealed 12:02 PM UTC" ])
    end

    it "is not a stepped-in page: a host stepped into a seat sees no step-in bar on it" do
      host.post "/games/#{id}/host/seats/france/phases/1/step-in"
      expect(host.response).to have_http_status(:redirect)
      host.get "/games/#{id}/host"
      expect(page.css(".banner--warning").map(&:text).join).to include("Still stepped into France's seat.") # the bar is drawn on other pages

      doc = history(host)

      expect(doc.css(".banner--warning").map(&:text).join).not_to match(/stepped|Acting/)
    end
  end

  describe "who can open it" do
    it "gives a stranger, a junk cookie and another game's host the one stranger response of every other page, and writes nothing" do
      histories = stranger_responses(created, suffix: "/history")
      hosts = stranger_responses(created, suffix: "/host")

      expect(histories.keys.size).to eq(3)
      histories.each do |condition, (existing, missing)|
        expect(existing).to eq(missing), "condition #{condition}: responses differ"
        expect(existing).to eq(hosts.fetch(condition).first), "condition #{condition}: not the host page's stranger response"
        expect(existing.first).to eq(404)
        expect(existing[1]).to include("We can't find that page.")
      end
    end

    it "writes nothing, sets no cookie and says no-store to a seat and to the host" do
      reveal_at(instant, 1)
      watched = -> { [ Phase.count, StepIn.count, Reissue.count, PositionEdit.count, Reopening.count, Draw.count, Seat.count, SavedOrder.count, Submission.count ] }

      expect { history(germany_phone) }.not_to change(&watched)
      expect(cookie_lines(germany_phone.response).grep(/\A(?:host|seat|step_in)_/)).to be_empty
      expect(germany_phone.response.headers["Cache-Control"]).to include("no-store")
      expect { history(host) }.not_to change(&watched)
      expect(cookie_lines(host.response).grep(/\A(?:host|seat|step_in)_/)).to be_empty
      expect(host.response.headers["Cache-Control"]).to include("no-store")
    end

    it "gives a seat that was reissued the stranger response at its next request" do
      history(germany_phone)
      game.reissue_seat!(game.seats.find_by(power: "germany"))

      germany_phone.get "/games/#{id}/history"

      expect(germany_phone.response).to have_http_status(:not_found)
    end
  end

  describe "the links in and back" do
    let(:history_href) { "/games/#{id}/history" }

    def link_to_history(doc) = doc.css("a[href='#{history_href}']")

    def win! = reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |center| [ center, :germany ] })

    it "puts a 'Game history' link on the host page of a game with no revealed phase, an open game, a reopened game and an over game" do
      host.get "/games/#{id}/host"
      expect(link_to_history(page).map { |link| link.text.strip }).to eq([ "Game history" ])

      reveal_at(instant, 1)
      host.get "/games/#{id}/host"
      expect(link_to_history(page).size).to eq(1)

      travel_to(instant + 1.minute) { game.reopen_latest!(1) }
      host.get "/games/#{id}/host"
      expect(link_to_history(page).size).to eq(1)
    end

    it "puts the link on the host page of an over game, in the Game over line and in the Host section" do
      win!
      host.get "/games/#{id}/host"

      expect(link_to_history(page)).not_to be_empty
      expect(page.css("div:has(> [data-game-over]) + a[href='#{history_href}']").size).to eq(1)
      expect(page.css(".host-section a[href='#{history_href}']").size).to eq(1)
    end

    it "puts the link on a seat page once a phase has been revealed, and not before" do
      germany_phone.get "/games/#{id}"
      expect(link_to_history(page(germany_phone))).to be_empty

      reveal_at(instant, 1)
      germany_phone.get "/games/#{id}"

      expect(link_to_history(page(germany_phone)).map { |link| link.text.strip }).to eq([ "Game history" ])
    end

    it "puts the link on the Game over line of an over game's seat page, and only there" do
      win!
      germany_phone.get "/games/#{id}"

      expect(page(germany_phone).css("div:has(> [data-game-over]) + a[href='#{history_href}']").size).to eq(1)
      expect(link_to_history(page(germany_phone)).size).to eq(1)
    end

    it "gives each results page a link back to the history, and no second one beside the Game over line of the last phase" do
      reveal_at(instant, 1)
      germany_phone.get "/games/#{id}/phases/1/results"
      expect(link_to_history(page(germany_phone)).map { |link| link.text.strip }).to eq([ "Game history" ])
      host.get "/games/#{id}/host/phases/1/results"
      expect(link_to_history(page).map { |link| link.text.strip }).to eq([ "Game history" ])
    end

    it "gives the last results page of an over game one link to the history, its back link" do
      win!
      host.get "/games/#{id}/host/phases/1/results"
      expect(page.css("[data-game-over]")).not_to be_empty
      expect(link_to_history(page).size).to eq(1)
      expect(page.css("div:has(> [data-game-over]) + a[href='#{history_href}']")).to be_empty
      germany_phone.get "/games/#{id}/phases/1/results"
      expect(link_to_history(page(germany_phone)).size).to eq(1)
    end
  end

  describe "the event log" do
    before do
      make_events!(1)
      reveal_at(instant + 1.minute, 1)
    end

    it "lists a step-in, a reissue and a board change made in phase 1 under it, oldest first in the kind order, with a time and no order" do
      england = game.seats.find_by(power: "england")
      england.save_orders!(phase(2), { "lon" => json_of(rules_order(:hold, :england, :lon)) }, submit: true)
      doc = history(germany_phone)
      item = doc.at_css("[data-timeline] > li")

      expect(log_texts(item)).to eq([ "The host reissued France's seat at 12:00 PM UTC.", "The host stepped in for France at 12:00 PM UTC.", "The host changed the board: BEL given to Germany at 12:00 PM UTC." ])
      expect(item.css("[data-event-log] time").map { |time| time["datetime"] }.uniq).to eq([ "2026-12-01T12:00:00Z" ])
      expect(doc.at_css("main").to_html).not_to match(/\bHold\b|\bLON\b|token|saved order|\d of \d/)
      expect(doc.css("[data-event-log]").size).to eq(1)
    end

    it "lists them in the host's view the same way" do
      expect(log_texts(history(host).at_css("[data-timeline] > li"))).to eq([ "The host reissued France's seat at 12:00 PM UTC.", "The host stepped in for France at 12:00 PM UTC.", "The host changed the board: BEL given to Germany at 12:00 PM UTC." ])
    end

    it "keeps the events of the open phase off a seat's page, and gives the host one block of them above the timeline, headed with its title" do
      england = game.seats.find_by(power: "england")
      england.save_orders!(phase(2), { "lon" => json_of(rules_order(:hold, :england, :lon)) }, submit: true)
      make_events!(2, time: instant + 5.minutes, change: { "action" => "owner_set", "center" => "hol", "to" => "germany" })

      seat_doc = history(germany_phone)
      expect(seat_doc.at_css("[data-open-block]")).to be_nil
      expect(seat_doc.css("[data-event-log]").size).to eq(1) # phase 1's alone
      expect(germany_phone.response.body).not_to include("5:00 PM")
      expect(germany_phone.response.body).not_to include("12:05 PM")

      doc = history(host)
      block = doc.at_css("[data-open-block]")
      expect(block.at_css("h2").text).to include("Fall 1901 · Movement")
      expect(log_texts(block)).to eq([ "The host reissued France's seat at 12:05 PM UTC.", "The host stepped in for France at 12:05 PM UTC.", "The host changed the board: HOL given to Germany at 12:05 PM UTC." ])
      expect(doc.css("[data-open-block], [data-timeline]").map(&:name)).to eq(%w[section ol]) # the block is above the timeline
      expect(block.text).not_to match(/\bHold\b|\bLON\b|saved order|\d of \d/)
    end

    it "shows the host no open-phase block when the open phase has no event" do
      expect(history(host).at_css("[data-open-block]")).to be_nil
    end
  end

  describe "a phase revealed more than once" do
    it "lists its events once and a reopening row for each reopening, oldest first" do
      make_events!(1)
      reveal_at(instant + 1.minute, 1)
      travel_to(instant + 2.minutes) { game.reopen_latest!(1) }
      reveal_at(instant + 3.minutes, 1)
      travel_to(instant + 4.minutes) { game.reopen_latest!(1) }
      reveal_at(instant + 5.minutes, 1)
      doc = history(germany_phone)

      expect(doc.css("[data-timeline] > li").size).to eq(1)
      texts = log_texts(doc)
      expect(texts.size).to eq(5)
      expect(texts.first(3)).to eq([ "The host reissued France's seat at 12:00 PM UTC.", "The host stepped in for France at 12:00 PM UTC.", "The host changed the board: BEL given to Germany at 12:00 PM UTC." ])
      expect(texts[3]).to start_with("The host reopened Spring 1901 · Movement at 12:02 PM UTC (revealed at 12:01 PM UTC)")
      expect(texts[4]).to start_with("The host reopened Spring 1901 · Movement at 12:04 PM UTC (revealed at 12:03 PM UTC)")
    end
  end

  describe "reopenings and what the removed phase held" do
    before do
      reveal_at(instant, 1)
      make_events!(2, time: instant + 1.minute)
      travel_to(instant + 2.minutes) { game.reopen_latest!(1) }
    end

    it "puts, in the host's open-phase block, the reopening's row with the removed phase's lines and no 'Results it replaced' link, and nothing in a seat's page" do
      doc = history(host)
      block = doc.at_css("[data-open-block]")

      expect(block.at_css("h2").text).to include("Spring 1901 · Movement")
      expect(log_texts(block).first).to start_with("The host reopened Spring 1901 · Movement at 12:02 PM UTC (revealed at 12:00 PM UTC)")
      expect(block.css("[data-removed] li").map { |line| reading_text(line) }).to eq([ "The host stepped in for France at 12:01 PM UTC.", "The host reissued France's seat at 12:01 PM UTC.", "The host changed the board: BEL given to Germany at 12:01 PM UTC." ])
      expect(block.text).not_to include("Results it replaced")
      expect(doc.at_css("[data-timeline]")).to be_nil
      seat_doc = history(germany_phone)
      expect(seat_doc.at_css("[data-open-block]")).to be_nil
      expect(seat_doc.css("[data-event-log]")).to be_empty
    end

    it "tells a seat only that the removed phase was removed, under the phase once it is revealed again; the host reads what it held" do
      reveal_at(instant + 3.minutes, 1)

      seat_doc = history(germany_phone)
      expect(log_texts(seat_doc)).to eq([ "The host reopened Spring 1901 · Movement at 12:02 PM UTC (revealed at 12:00 PM UTC); Fall 1901 · Movement was removed. Results it replaced" ])
      expect(seat_doc.css("[data-removed]")).to be_empty
      expect(germany_phone.response.body).not_to match(/stepped in|seat reissued|BEL given/)

      host_doc = history(host)
      expect(host_doc.at_css("[data-timeline] > li")).not_to be_nil
      expect(host_doc.css("[data-timeline] [data-removed] li").map { |line| reading_text(line) }).to eq(
        [ "The host stepped in for France at 12:01 PM UTC.", "The host reissued France's seat at 12:01 PM UTC.", "The host changed the board: BEL given to Germany at 12:01 PM UTC." ]
      )
      expect(host_doc.at_css("[data-open-block]")).to be_nil
    end
  end

  describe "a reopening of a game that had ended" do
    it "has a row with no removed-phase line, for a seat and for the host" do
      reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |center| [ center, :germany ] })
      expect(game).to be_over
      travel_to(instant) { game.reopen_latest!(1) }
      travel_to(instant + 1.minute) { game.open_phase.reveal! }

      [ germany_phone, host ].each do |viewer|
        doc = history(viewer)

        expect(log_texts(doc).size).to eq(1)
        expect(log_texts(doc).first).to start_with("The host reopened Fall 1901 · Retreat at 12:00 PM UTC (revealed at")
        expect(doc.text).not_to include("was removed")
        expect(doc.css("[data-removed]")).to be_empty
      end
    end
  end

  describe "a reopening whose removed phase held nothing to list" do
    it "draws no list for the host, which would show as a bare bar under the row" do
      game.open_phase.reveal!
      travel_to(instant) { game.reopen_latest!(1) }
      travel_to(instant + 1.minute) { game.open_phase.reveal! }

      doc = history(host)

      expect(log_texts(doc).first).to include("was removed")
      expect(doc.css("[data-removed]")).to be_empty
    end
  end

  # A row is one sentence that names who acted, with its time inline right after the verb phrase (never a line of its own), and the power
  # chip is hidden from a screen reader because the sentence names the power. The same holds for the lines of a removed phase and for a draw.
  describe "a row is one sentence that names who acted" do
    def rows_of(doc) = doc.css("[data-event-log] > li, [data-removed] > li")

    def expect_sentence_rows(doc)
      rows = rows_of(doc)
      expect(rows).not_to be_empty
      rows.each do |row|
        text = reading_text(row)
        expect(text).to match(/\A(?:The host |The host reopened |[A-Z][a-z]+ said )/), text # who acted comes first
        expect(text).to match(/ at \d{1,2}:\d{2} (?:AM|PM) UTC/), text # its time is inline, in the sentence
        expect(row.css("> time")).to be_empty, text # never a time of its own beside the sentence
        expect(row.css("> span[aria-hidden=true] .power-badge").size).to be <= 1
        expect(row.css("> .power-badge")).to be_empty, text # the chip is always wrapped, so a screen reader reads the sentence once
      end
    end

    it "holds for step-ins, reissues, board changes and reopenings in the timeline, and for the removed phase's lines for the host" do
      reveal_at(instant, 1)
      make_events!(2, time: instant + 1.minute)
      travel_to(instant + 2.minutes) { game.reopen_latest!(1) }
      reveal_at(instant + 3.minutes, 1)
      doc = history(host)

      expect_sentence_rows(doc)
      expect(rows_of(doc).map { |row| reading_text(row) }.join(" ")).to include("The host reopened Spring 1901 · Movement at 12:02 PM UTC (revealed at 12:00 PM UTC); Fall 1901 · Movement was removed.")
      expect(doc.css("[data-removed] li").size).to eq(3)
    end

    it "holds for a draw and for the draw withdrawn" do
      reveal_at(instant, 1)
      make_events!(2, time: instant + 1.minute)
      travel_to(instant + 2.minutes) { game.declare_draw!(1) }
      expect_sentence_rows(history(host))
      expect(history(germany_phone).css("[data-standing-draw]").text.squish).to include("The host declared a draw that the table agreed at 12:02 PM UTC")
    end
  end

  describe "a standing draw" do
    before do
      reveal_at(instant, 1)
      make_events!(2, time: instant + 1.minute)
      travel_to(instant + 2.minutes) { game.declare_draw!(1) }
    end

    it "is the first row of the page for a seat, naming the removed phase, with nothing it held and no 'Game over' line" do
      doc = history(germany_phone)
      row = doc.at_css("[data-standing-draw]")

      expect(row.text.squish).to start_with("The host declared a draw that the table agreed at 12:02 PM UTC; Fall 1901 · Movement was removed.")
      expect(row.text).to include("Fall 1901 · Movement was removed")
      expect(row.css("[data-removed]")).to be_empty
      expect(doc.css("[data-standing-draw], [data-timeline]").map(&:name)).to eq(%w[section ol])
      expect(doc.css("[data-game-over]")).to be_empty
      expect(germany_phone.response.body).not_to match(/stepped in|seat reissued|BEL given/)
    end

    it "gives the host the removed phase's lines too, and lists the draw once" do
      doc = history(host)

      expect(doc.css("[data-standing-draw] [data-removed] li").map { |line| reading_text(line) }).to eq(
        [ "The host stepped in for France at 12:01 PM UTC.", "The host reissued France's seat at 12:01 PM UTC.", "The host changed the board: BEL given to Germany at 12:01 PM UTC." ]
      )
      expect(doc.text.scan("a draw that the table agreed").size).to eq(1)
      expect(doc.at_css("[data-open-block]")).to be_nil
    end

    it "shows a withdrawn draw under its phase, marked, once the host reopened the phase and revealed it again" do
      travel_to(instant + 3.minutes) { game.reopen_latest!(1) }
      reveal_at(instant + 4.minutes, 1)

      doc = history(germany_phone)
      expect(doc.at_css("[data-standing-draw]")).to be_nil
      texts = log_texts(doc)
      expect(texts.first).to start_with("The host declared a draw that the table agreed at 12:02 PM UTC; Fall 1901 · Movement was removed.")
      expect(texts.first).to include("It was withdrawn when the host reopened Spring 1901 · Movement.")
      expect(texts.second).to start_with("The host reopened Spring 1901 · Movement at 12:03 PM UTC")
    end
  end

  describe "a game that ended by a solo victory" do
    it "shows the Game over line, without a history link of its own on this page" do
      reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |center| [ center, :germany ] })
      doc = history(germany_phone)

      expect(doc.css("[data-game-over]").map { |line| line.text.squish }).to eq([ "Game over: Germany won with 18 supply centers." ])
      expect(doc.css("a[href='/games/#{id}/history']")).to be_empty
    end

    it "shows no Game over line in a game that has not ended" do
      reveal_at(instant, 1)

      expect(history(germany_phone).css("[data-game-over]")).to be_empty
    end
  end

  describe "a new kind of event" do
    around do |example|
      Dir.mktmpdir do |directory|
        FileUtils.mkdir_p(File.join(directory, "histories", "entries"))
        File.write(File.join(directory, "histories", "entries", "_flag.html.erb"), "<span data-flag><%= entry.id %> <%= host %></span>")
        original = HistoriesController.view_paths
        HistoriesController.prepend_view_path(directory)
        begin
          example.run
        ensure
          HistoriesController.view_paths = original
        end
      end
    end

    it "draws a source's entry with its own template under its phase, and a host-only one only to the host" do
      reveal_at(instant, 1)
      flag = Data.define(:kind, :created_at, :phase, :id, :host_only) { def host_only? = host_only }
      stub_const("Game::HISTORY_SOURCES", Game::HISTORY_SOURCES + [ :flag_entries ])
      stub_const("Game::SEAT_HISTORY_ORDER", Game::SEAT_HISTORY_ORDER.merge(flag: 9))
      Game.class_eval do
        define_method(:flag_entries) do
          [ flag.new(kind: :flag, created_at: Time.utc(2026, 12, 1, 12, 0, 1), phase: history.first, id: 1, host_only: false),
            flag.new(kind: :flag, created_at: Time.utc(2026, 12, 1, 12, 0, 1), phase: history.first, id: 2, host_only: true) ]
        end
      end
      begin
        seat_doc = history(germany_phone)
        expect(seat_doc.css("[data-timeline] [data-event-log] > li.event-log__row [data-flag]").map { |node| node.text.squish }).to eq([ "1 false" ])
        host_doc = history(host)
        expect(host_doc.css("[data-timeline] [data-event-log] > li.event-log__row [data-flag]").map { |node| node.text.squish }).to eq([ "1 true", "2 true" ])
      ensure
        Game.class_eval { remove_method(:flag_entries) }
      end
    end
  end

  describe "the number of queries" do
    # A game of `revealed` phases, each of the five kinds of entry at least once: a step-in, a reissue and a board change in phase 1, and a draw and
    # a reopening that withdrew it, under the last revealed phase, whose reveal came again; the open phase holds a step-in. Includes skips its
    # preload when there are no rows, so both games hold some of each kind or the counts would differ for the wrong reason.
    def build_world(count)
      created = create_game(power: "england")
      world = created.game
      france = world.take_seat!("france").first
      seat_token = world.take_seat!("germany").last
      travel_to(instant) do
        StepIn.record!(phase: world.open_phase, seat: france)
        world.reissue_seat!(france)
        world.edit_position!(1, board_change)
      end
      count.times do # every revealed phase holds an event, so the entries grow with the phases and a per-entry query would show
        StepIn.record!(phase: world.open_phase, seat: france)
        revealed_phase_with(world, outcomes: [])
      end
      StepIn.record!(phase: world.open_phase, seat: france)
      world.declare_draw!(count)
      world.reopen_latest!(count)
      world.phases.find_by(number: count).reveal!
      StepIn.record!(phase: world.open_phase, seat: france)
      seat = open_session.tap { |phone| phone.get "/games/#{world.public_id}/seat-link", params: { token: seat_token } }
      [ world, created.session, seat ]
    end

    def queries_for(world, session)
      session.get "/games/#{world.public_id}/history" # a first request warms what only a first one reads
      expect(session.response).to have_http_status(:ok)
      queries = []
      counter = ->(*, payload) { queries << payload[:sql] unless payload[:name] == "SCHEMA" }
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { session.get "/games/#{world.public_id}/history" }
      queries.size
    end

    it "runs the same number for a game of 5 phases and one of 60, for the host and for a seat" do
      small = build_world(5)
      large = build_world(60)

      expect(queries_for(*large.values_at(0, 1))).to eq(queries_for(*small.values_at(0, 1)))
      expect(queries_for(*large.values_at(0, 2))).to eq(queries_for(*small.values_at(0, 2)))
      expect(large.first.history.count).to eq(60)
      expect(Nokogiri::HTML5(large.third.response.body).css("[data-timeline] > li").size).to eq(60)
      expect(Nokogiri::HTML5(large.second.response.body).css("[data-open-block]").size).to eq(1) # the host's block, the open phase's step-in
      expect(Nokogiri::HTML5(large.second.response.body).css("[data-event-log]").size).to be >= 2
    end
  end
end
