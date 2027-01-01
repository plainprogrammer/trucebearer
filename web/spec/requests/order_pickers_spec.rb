require "rails_helper"
require_relative "../support/rules_helpers"

RSpec.describe "The picker steps", type: :request do
  include RulesHelpers
  let(:created) { create_game(power: "england") }
  let(:id) { created.game.public_id }
  let(:phone) { created.session }
  let(:base) { "/games/#{id}/phases/1/orders" }
  def page = Nokogiri::HTML5(phone.response.body)
  # Every choice in the order drawn: a form that saves, or a link to a later step.
  def choices = page.css(".picker .picker__choice").map { |choice| choice.ancestors("form, a").first }
  def words = page.css(".picker .picker__choice").map { |choice| choice.text.squish }
  def choice(text) = choices.find { |control| control.at_css(".picker__choice").text.squish == text }
  def headings = page.css(".picker h2.result-group__title").map(&:text)

  it "offers Hold and Support to the army in Liverpool, no Convoy, then the places it can move to; the draft names the unit" do
    phone.get "#{base}/lvp"
    expect(phone.response).to have_http_status(:ok)
    expect(page.at_css("h1").text).to eq("What should it do?")
    expect(words).to eq([ "Hold", "Support", "Clyde (CLY)", "Edinburgh (EDI)", "Wales (WAL)", "Yorkshire (YOR)" ])
    expect(headings).to eq([ "Move to" ])
    expect(page.at_css(".picker__draft").text.squish).to include("Army in Liverpool (LVP)")
    expect(page.at_css(".app-actions a").text).to eq("Back")
  end

  it "saves a hold with the form's own fields, one PUT, then lands on the screen" do
    phone.get "#{base}/lvp"
    form = choice("Hold")
    expect(form["action"]).to eq(base)
    phone.put form["action"], params: { orders: { "lvp" => form.at_css("input[name='orders[lvp]']")["value"] } }
    expect(phone.response).to have_http_status(:see_other)
    expect(created.game.seats.find_by(power: "england").orders_for(created.game.current_phase).keys).to eq([ "lvp" ])
    phone.follow_redirect!
    expect(page.css(".unit-row__body").last.text.squish).to eq("Army in Liverpool (LVP) Hold")
    expect(page.at_css(".submit-bar").text.squish).to include("1 of 3 ordered")
  end

  it "saves a move from the row of its place, one PUT" do
    phone.get "#{base}/lvp"
    form = choice("Yorkshire (YOR)")
    phone.put form["action"], params: { orders: { "lvp" => form.at_css("input[name='orders[lvp]']")["value"] } }
    expect(phone.response).to have_http_status(:see_other)
    phone.follow_redirect!
    expect(page.css(".unit-row__body").last.text.squish).to eq("Army in Liverpool (LVP) Move to Yorkshire (YOR)")
  end

  it "clears a saved order with the picker's own No order button, and a submitted seat goes back to Not submitted" do
    england = created.game.seats.find_by(power: "england")
    england.save_orders!(created.game.current_phase, { "lvp" => json_of(rules_order(:hold, :england, :lvp)) }, submit: true)
    phone.get "#{base}/lvp"
    expect(words).to eq([ "Hold", "Support", "No order (holds)", "Clyde (CLY)", "Edinburgh (EDI)", "Wales (WAL)", "Yorkshire (YOR)" ])
    form = choice("No order (holds)")
    expect(form.at_css("input[name='orders[lvp]']")["value"]).to eq("")
    phone.post form["action"], params: form.css("input").to_h { |input| [ input["name"], input["value"] ] }
    expect(phone.response).to have_http_status(:see_other)
    phone.follow_redirect!
    expect(page.css(".unit-row__order").map { |row| row.text.squish }).to eq(%w[holds holds holds])
    expect(page.at_css(".save-status__rest").text).to eq("Saved, not submitted yet")
    expect(england.orders_for(created.game.current_phase.reload)).to be_empty
  end

  # England's army in London with a French fleet in the North Sea: a "by convoy" row, and places only a convoy can reach.
  def place_convoy_route
    created.game.current_phase.update_columns(position: rules_position(units: [ [ :england, :army, :lon ], [ :france, :fleet, :nth ] ]))
  end

  it "draws the unit, the buttons, No order apart from them, then each list under its heading" do
    place_convoy_route
    created.game.seats.find_by(power: "england").save_orders!(created.game.current_phase, { "lon" => json_of(rules_order(:hold, :england, :lon)) })
    phone.get "#{base}/lon"

    parts = page.css(".picker > *").filter_map do |node|
      if node["class"].to_s.include?("picker__draft") then "unit"
      elsif node["class"].to_s.include?("confirm__actions") then node.css(".picker__choice").map { |choice| choice.text.squish }
      else node.at_css("h2")&.text
      end
    end
    expect(parts).to eq([ "unit", [ "Hold", "Support" ], [ "No order (holds)" ], "Move to", "Needs a convoy" ])
    expect(words).to include("Yorkshire (YOR)", "Yorkshire (YOR) by convoy", "Norway (NWY)")
    expect(choice("Yorkshire (YOR) by convoy").at_css(".picker__note").text).to eq("another power's fleet")
  end

  it "names each list by its heading" do
    place_convoy_route
    phone.get "#{base}/lon"

    lists = page.css(".picker ul.list")
    expect(lists.map { |list| page.at_css("h2##{list['aria-labelledby']}").text }).to eq([ "Move to", "Needs a convoy" ])
  end

  # The seat's own fleet gives no "by convoy" row, and the server still accepts the order (docs/behavior/orders.md, "Order pickers").
  it "saves a 'by convoy' order the screens do not offer, shows it, and a later pick replaces it" do
    created.game.current_phase.update_columns(position: rules_position(units: [ [ :england, :army, :lon ], [ :england, :fleet, :nth ] ]))
    phone.put base, params: { orders: { "lon" => json_of(rules_order(:move_via_convoy, :england, :lon, to: "yor")) } }
    expect(phone.response).to have_http_status(:see_other)
    phone.follow_redirect!
    army = -> { page.css(".unit-row__body").map { |row| row.text.squish }.grep(/\AArmy/).sole }
    expect(army.()).to eq("Army in London (LON) Move to Yorkshire (YOR) by convoy")

    phone.get "#{base}/lon"
    expect(words).to include("Yorkshire (YOR)")
    expect(words).not_to include("Yorkshire (YOR) by convoy")
    form = choice("Wales (WAL)")
    phone.put form["action"], params: { orders: { "lon" => form.at_css("input[name='orders[lon]']")["value"] } }
    phone.follow_redirect!
    expect(army.()).to eq("Army in London (LON) Move to Wales (WAL)")
  end

  it "offers a stepped-in host the same choices and saves for that seat" do
    hosted = create_game(power: "germany") # a host cannot step into the seat they play
    gid = hosted.game.public_id
    england, token = hosted.game.take_seat!("england")
    player = open_session
    player.get "/games/#{gid}/seat-link?token=#{token}"
    player.get "/games/#{gid}/phases/1/orders/lvp"
    own = Nokogiri::HTML5(player.response.body).css(".picker .picker__choice").map { |node| node.text.squish }

    host = hosted.session
    host.post "/games/#{gid}/host/seats/england/phases/1/step-in"
    host.get "/games/#{gid}/host/seats/england/phases/1/orders/lvp"
    stepped = Nokogiri::HTML5(host.response.body)

    expect(own).to include("Hold", "Yorkshire (YOR)")
    expect(stepped.css(".picker .picker__choice").map { |node| node.text.squish }).to eq(own)
    form = stepped.css(".picker form").find { |node| node.text.squish == "Yorkshire (YOR)" }
    expect(form["action"]).to eq("/games/#{gid}/host/seats/england/phases/1/orders")
    host.put form["action"], params: { orders: { "lvp" => form.at_css("input[name='orders[lvp]']")["value"] } }
    expect(host.response).to have_http_status(:see_other)
    expect(england.orders_for(hosted.game.current_phase)["lvp"].to_h).to include("type" => "move")
  end

  # Over real pages: follow the page's own links, read the forms' fields, compare to the gem's legal orders.
  def crawl(path, province, found = [])
    phone.get path
    expect(phone.response).to have_http_status(:ok), path
    choices.each do |control|
      if control.name == "form"
        found << control.at_css("input[name='orders[#{province}]']")["value"]
      else
        crawl(control["href"], province, found)
      end
    end
    found
  end

  it "reaches exactly the legal orders of England's three units through the page's own links and forms" do
    position = created.game.current_phase.position
    position.units.select { |u| u.power == :england }.each do |unit|
      province = unit.location.province.to_s
      legal = RulesEngine.legal_orders(position, unit).map { |order| JSON.generate(order.to_h) }
      expect(crawl("#{base}/#{province}", province).reject(&:empty?)).to match_array(legal), province
    end
  end

  it "has no script, handler or data-action in any step, and no new import-map pin" do
    [ "#{base}/lvp", "#{base}/lvp?draft%5Bkind%5D=support" ].each do |path|
      phone.get path
      expect(page.at_css("body").css("script")).to be_empty, path
      expect(phone.response.body).not_to match(/\sonclick=|\sonsubmit=|data-action=/), path
    end
    expect(Rails.application.importmap.packages.keys).to match_array(%w[application @hotwired/turbo-rails @hotwired/stimulus @hotwired/stimulus-loading])
  end

  it "sends an old or unknown draft, or a whole order, to the first screen, saves nothing and echoes nothing" do
    [ "draft%5Bkind%5D=teleport", "draft%5Bkind%5D=move", "draft%5Bkind%5D=retreat", "draft%5Bto%5D=zzz", "draft%5Bkind%5D=move&draft%5Bto%5D=xyz", "draft%5Bkind%5D=support&draft%5Btarget%5D=zzz",
      "draft%5Bkind%5D=convoy", "draft%5Bbad%5D=1", "draft=text", "draft%5B%5D=a", "draft%5Bkind%5D%5B%5D=move" ].each do |query|
      phone.get "#{base}/lvp?#{query}"
      expect(phone.response).to have_http_status(:see_other), query
      expect(phone.response.location).to end_with("#{base}/lvp")
      %w[xyz teleport zzz text].each { |echoed| expect(phone.response.body).not_to include(echoed), "#{query} echoed #{echoed}" }
    end
    expect(SavedOrder.count).to eq(0)
  end

  it "gives the stranger response for a province that is not the seat's unit and for a phase that is not reachable" do
    [ "par", "xyz", "LVP" ].each do |province|
      phone.get "#{base}/#{province}"
      expect(phone.response).to have_http_status(:not_found), province
    end
    phone.get "/games/#{id}/phases/2/orders/lvp" # a number above the latest phase: a page a reopening may have removed
    expect(phone.response).to have_http_status(:see_other)
    expect(phone.response.location).to eq("http://www.example.com/games/#{id}")
    phone.get "/games/#{id}/phases/01/orders/lvp"
    expect(phone.response).to have_http_status(:not_found)
    expect(SavedOrder.count).to eq(0)
  end

  it "sends a revealed phase's step URL to that phase's results, before it looks at the province" do
    created.session.post "/games/#{id}/host/phases/1/reveal"
    [ "#{base}/lvp", "#{base}/par", "#{base}/lvp?draft%5Bkind%5D=move" ].each do |path| # par is not the seat's unit: still the redirect
      phone.get path
      expect(phone.response).to have_http_status(:see_other), path
      expect(phone.response.headers["Location"]).to end_with("/games/#{id}/phases/1/results"), path
    end
  end

  it "carries no-store, the Turbo no-cache meta and no-referrer" do
    phone.get "#{base}/lvp"
    expect(phone.response.headers["Cache-Control"]).to include("no-store")
    expect(phone.response.headers["Referrer-Policy"]).to eq("no-referrer")
    expect(page.at_css("meta[name='turbo-cache-control'][content='no-cache']")).to be_present
    expect(page.css("a[href]").map { |a| a["href"] }).to all(start_with("/")) # no link off the app
  end

  it "keeps a draft out of the logged request line, percent-encoded brackets included" do
    env = Rack::MockRequest.env_for("/x?draft%5Bto%5D=bel&draft%5Bkind%5D=move")
    request = ActionDispatch::Request.new(Rails.application.env_config.merge(env))
    expect(request.filtered_path).not_to include("bel")
    expect(request.filtered_path).not_to include("move")
  end

  # The picker of a dislodged unit. England's army in LON was dislodged from YOR (WAL is its one way out), its
  # fleet in NTH was dislodged from NWG (it has several ways), and its army in EDI has no way out at all.
  describe "in a retreat phase" do
    let(:phase) { created.game.current_phase }
    let(:england) { created.game.seats.find_by(power: "england") }

    before do
      phase.update_columns(position: rules_position(
        units: [ [ :germany, :army, :yor ], [ :germany, :army, :cly ], [ :germany, :army, :lvp ], [ :germany, :army, :tyr ] ],
        phase: "retreat",
        dislodged: [ [ :england, :army, :lon, :yor ], [ :england, :fleet, :nth, :nwg ], [ :england, :army, :edi, :cly ], [ :austria, :army, :vie, :boh ] ]
      ))
    end

    it "offers Disband above the places to retreat to, and the unit's own words in the draft" do
      phone.get "#{base}/lon"
      expect(phone.response).to have_http_status(:ok)
      expect(words).to eq([ "Disband", "Wales (WAL)" ])
      expect(headings).to eq([ "Retreat to" ])
      expect(page.at_css(".picker__draft").text.squish).to include("Army in London (LON)")
      expect(choice("Disband").at_css("input[name='orders[lon]']")["value"]).to eq(json_of(rules_order(:disband, :england, :lon)))
    end

    it "saves a retreat from the row of its place" do
      phone.get "#{base}/lon"
      form = choice("Wales (WAL)")
      phone.put form["action"], params: { orders: { "lon" => form.at_css("input[name='orders[lon]']")["value"] } }
      expect(phone.response).to have_http_status(:see_other)
      expect(england.orders_for(phase.reload)["lon"].to_h).to include("type" => "retreat", "destination" => { "province" => "wal", "coast" => nil })
    end

    it "offers No order (disbands) once an order is saved, and the button clears it" do
      england.save_orders!(phase, { "lon" => json_of(rules_order(:disband, :england, :lon)) })
      phone.get "#{base}/lon"
      expect(words).to eq([ "Disband", "No order (disbands)", "Wales (WAL)" ])
      expect(choice("No order (disbands)").at_css("input[name='orders[lon]']")["value"]).to eq("")
    end

    it "reaches exactly the legal orders of each dislodged unit that has an option through the page's own links and forms" do
      position = phase.position
      %w[lon nth].each do |province|
        unit = position.dislodged_units.map(&:unit).find { |u| u.location.province.to_s == province }
        legal = RulesEngine.legal_orders(position, unit).map { |order| JSON.generate(order.to_h) }
        expect(crawl("#{base}/#{province}", province).reject(&:empty?)).to match_array(legal), province
      end
    end

    it "gives the stranger response for a unit with only a disband, another power's dislodged unit and a province nothing was dislodged from" do
      %w[edi vie yor xyz].each do |province|
        phone.get "#{base}/#{province}"
        expect(phone.response).to have_http_status(:not_found), province
      end
    end

    it "sends any draft to the first screen" do
      [ "draft%5Bkind%5D=move", "draft%5Bkind%5D=retreat", "draft%5Bkind%5D=retreat&draft%5Bto%5D=wal" ].each do |query|
        phone.get "#{base}/lon?#{query}"
        expect(phone.response).to have_http_status(:see_other), query
        expect(phone.response.location).to end_with("#{base}/lon")
      end
      expect(SavedOrder.count).to eq(0)
    end

    it "lists each coast of a fleet's split-coast retreat on its own row" do
      phase.update_columns(position: rules_position(units: [ [ :germany, :fleet, :bre ] ], phase: "retreat", dislodged: [ [ :england, :fleet, :mao, :bre ] ]))
      phone.get "#{base}/mao"
      expect(words).to include("Spain (SPA), north coast", "Spain (SPA), south coast")
    end
  end

  # The picker of a home center to build on, and of a unit to disband. England owns LON, EDI, LVP and NWY and has three
  # units away from home, so it is owed one build and may build in any of its three home centers.
  describe "in an adjustment phase" do
    let(:phase) { created.game.current_phase }
    let(:england) { created.game.seats.find_by(power: "england") }
    let(:away) { [ [ :england, :army, :yor ], [ :england, :army, :wal ], [ :england, :fleet, :nth ] ] }
    let(:owned) { { lon: :england, edi: :england, lvp: :england, nwy: :england } }

    before { phase.update_columns(position: rules_position(units: away, ownership: owned, phase: "adjustment", season: "fall")) }

    context "when a build is due" do
      it "keeps the builds as one list with no heading and no button" do
        phone.get "#{base}/lon"

        expect(page.css(".picker ul.list").map { |list| list["aria-labelledby"] }).to eq([ nil ])
        expect([ headings, page.css(".picker .confirm__actions").size ]).to eq([ [], 0 ])
      end

      it "offers exactly the builds the gem lists for the province, and names the province in the draft" do
        phone.get "#{base}/lon"

        expect(phone.response).to have_http_status(:ok)
        expect(page.at_css("h1").text).to eq("What to build?")
        expect(choices.map { |li| li.text.squish }).to eq(%w[Army Fleet])
        expect(page.at_css(".picker__draft").text.squish).to eq("Build in London (LON)")
        expect(choices.map { |li| li.at_css("input[name='orders[lon]']")["value"] }).to eq(
          RulesEngine.legal_builds(phase.position, "england").map(&:to_h).select { |h| h["at"] == "lon" }.map { |h| JSON.generate(h) }
        )
        expect(page.at_css(".app-actions a")["href"]).to eq(base)
      end

      it "saves the picked build from the form, then lands on the order screen" do
        phone.get "#{base}/lvp"
        form = choices.first
        phone.put form["action"], params: { orders: { "lvp" => form.at_css("input[name='orders[lvp]']")["value"] } }

        expect(phone.response).to have_http_status(:see_other)
        expect(england.orders_for(phase.reload)["lvp"].to_h).to include("type" => "build", "unit_type" => "army")
      end

      it "offers No build here once a build is saved, and the button clears it" do
        england.save_orders!(phase, { "lon" => json_of(rules_order(:build, :england, :lon, unit_type: "army", coast: nil)) })
        phone.get "#{base}/lon"

        expect(choices.map { |li| li.text.squish }).to eq([ "Army", "Fleet", "No build here" ])
        expect(choices.last.at_css("input[name='orders[lon]']")["value"]).to eq("")
      end

      it "reaches exactly the builds the gem lists, through the page's own forms, for every free home center" do
        legal = RulesEngine.legal_builds(phase.position, "england").map { |order| JSON.generate(order.to_h) }
        found = %w[edi lon lvp].flat_map { |province| crawl("#{base}/#{province}", province) }

        expect(found).to match_array(legal)
      end

      it "gives the stranger response for a province that is not a free home center, and for a unit with no disband due" do
        %w[nwy yor nth par xyz].each do |province|
          phone.get "#{base}/#{province}"
          expect(phone.response).to have_http_status(:not_found), province
        end
      end

      it "gives the stranger response for a home center that has a unit on it" do
        phase.update_columns(position: rules_position(units: away + [ [ :england, :army, :lon ] ], ownership: owned, phase: "adjustment", season: "fall"))

        phone.get "#{base}/lon"
        expect(phone.response).to have_http_status(:not_found)
      end

      it "sends a draft, which a build has none of, back to step 1" do
        phone.get "#{base}/lon?draft%5Bkind%5D=build"

        expect(phone.response).to have_http_status(:see_other)
        expect(phone.response.location).to end_with("#{base}/lon")
      end
    end

    context "when a build is due on a split coast" do
      let(:created) { create_game(power: "russia") }
      let(:away) { [ [ :russia, :army, :pru ], [ :russia, :army, :gal ], [ :russia, :army, :ukr ] ] }
      let(:owned) { { mos: :russia, sev: :russia, stp: :russia, war: :russia } }

      it "offers each coast as its own build and says which in words" do
        phone.get "#{base}/stp"

        expect(choices.map { |li| li.text.squish }).to eq([ "Army", "Fleet, north coast", "Fleet, south coast" ])
        expect(page.at_css(".picker__draft").text.squish).to eq("Build in St Petersburg (STP)")
        expect(crawl("#{base}/stp", "stp")).to match_array(
          RulesEngine.legal_builds(phase.position, "russia").map(&:to_h).select { |h| h["at"] == "stp" }.map { |h| JSON.generate(h) }
        )
      end
    end

    context "when two disbands are due" do
      let(:owned) { { lon: :england } }

      it "offers Disband to a unit of the seat's, with the unit in the draft" do
        phone.get "#{base}/yor"

        expect(phone.response).to have_http_status(:ok)
        expect([ page.css(".picker ul.list").size, headings, page.css(".picker .confirm__actions").size ]).to eq([ 1, [], 0 ])
        expect(page.at_css("h1").text).to eq("Disband this unit?")
        expect(choices.map { |li| li.text.squish }).to eq(%w[Disband])
        expect(page.at_css(".picker__draft").text.squish).to include("Army in Yorkshire (YOR)")
        expect(choices.first.at_css("input[name='orders[yor]']")["value"]).to eq(json_of(rules_order(:disband, :england, :yor)))
      end

      it "offers No disband (keeps it) once a disband is saved, and the button clears it" do
        england.save_orders!(phase, { "yor" => json_of(rules_order(:disband, :england, :yor)) })
        phone.get "#{base}/yor"

        expect(choices.map { |li| li.text.squish }).to eq([ "Disband", "No disband (keeps it)" ])
        expect(choices.last.at_css("input[name='orders[yor]']")["value"]).to eq("")
      end

      it "reaches exactly each unit's legal orders through the page's own forms" do
        position = phase.position
        position.units.each do |unit|
          province = unit.location.province.to_s
          legal = RulesEngine.legal_orders(position, unit).map { |order| JSON.generate(order.to_h) }
          expect(crawl("#{base}/#{province}", province).reject(&:empty?)).to match_array(legal), province
        end
      end

      it "gives the stranger response for a home center to build in (no build is due) and for a province with no unit of the seat's" do
        %w[lon edi par xyz].each do |province|
          phone.get "#{base}/#{province}"
          expect(phone.response).to have_http_status(:not_found), province
        end
      end
    end

    context "when nothing is due" do
      let(:owned) { { lon: :england, edi: :england, lvp: :england } }

      it "gives the stranger response for every province" do
        %w[lon yor nth].each do |province|
          phone.get "#{base}/#{province}"
          expect(phone.response).to have_http_status(:not_found), province
        end
      end
    end
  end
end
