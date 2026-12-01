require "rails_helper"
require_relative "../support/rules_helpers"

RSpec.describe "The picker steps", type: :request do
  include RulesHelpers
  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "england") }
  let(:id) { created.game.public_id }
  let(:phone) { created.session }
  let(:base) { "/games/#{id}/phases/1/orders" }
  def page = Nokogiri::HTML5(phone.response.body)
  def choices = page.css(".picker .list li")

  it "offers Hold, Move and Support to the army in Liverpool, and no Convoy; the draft names the unit (AC-2.1, AC-2.14)" do
    phone.get "#{base}/lvp"
    expect(phone.response).to have_http_status(:ok)
    expect(choices.map { |li| li.text.squish }).to eq(%w[Hold Move Support])
    expect(page.at_css(".picker__draft").text.squish).to include("Army in Liverpool (LVP)")
    expect(page.at_css(".app-actions a").text).to eq("Back")
  end

  it "saves a hold with the form's own fields, one PUT, then lands on the screen (AC-2.2, AC-3.1)" do
    phone.get "#{base}/lvp"
    form = choices.first.at_css("form")
    expect(form["action"]).to eq(base)
    phone.put form["action"], params: { orders: { "lvp" => form.at_css("input[name='orders[lvp]']")["value"] } }
    expect(phone.response).to have_http_status(:see_other)
    expect(created.game.seats.find_by(power: "england").orders_for(created.game.current_phase).keys).to eq([ "lvp" ])
    phone.follow_redirect!
    expect(page.css(".unit-row__body").last.text.squish).to eq("Army in Liverpool (LVP) Hold")
    expect(page.at_css(".submit-bar").text.squish).to include("1 of 3 ordered")
  end

  it "clears a saved order with the picker's own No order button, and a submitted seat goes back to Not submitted (AC-2.3, AC-4.3)" do
    england = created.game.seats.find_by(power: "england")
    england.save_orders!(created.game.current_phase, { "lvp" => json_of(rules_order(:hold, :england, :lvp)) }, submit: true)
    phone.get "#{base}/lvp"
    expect(choices.map { |li| li.text.squish }).to eq([ "Hold", "Move", "Support", "No order (holds)" ])
    form = choices.last.at_css("form")
    expect(form.at_css("input[name='orders[lvp]']")["value"]).to eq("")
    phone.post form["action"], params: form.css("input").to_h { |input| [ input["name"], input["value"] ] }
    expect(phone.response).to have_http_status(:see_other)
    phone.follow_redirect!
    expect(page.css(".unit-row__order").map { |row| row.text.squish }).to eq(%w[holds holds holds])
    expect(page.at_css(".submit-bar__state").text).to eq("Not submitted")
    expect(england.orders_for(created.game.current_phase.reload)).to be_empty
  end

  # AC-2.10 over real pages: follow the page's own links, read the forms' fields, compare to the gem's legal orders.
  def crawl(path, province, found = [])
    phone.get path
    expect(phone.response).to have_http_status(:ok), path
    choices.each do |li|
      if (form = li.at_css("form"))
        found << form.at_css("input[name='orders[#{province}]']")["value"]
      else
        crawl(li.at_css("a")["href"], province, found)
      end
    end
    found
  end

  it "reaches exactly the legal orders of England's three units through the page's own links and forms (AC-2.10, AC-3.5)" do
    position = created.game.current_phase.position
    position.units.select { |u| u.power == :england }.each do |unit|
      province = unit.location.province.to_s
      legal = RulesEngine.legal_orders(position, unit).map { |order| JSON.generate(order.to_h) }
      expect(crawl("#{base}/#{province}", province).reject(&:empty?)).to match_array(legal), province
    end
  end

  it "has no script, handler or data-action in any step, and no new import-map pin (AC-3.5)" do
    phone.get "#{base}/lvp?draft%5Bkind%5D=move"
    body = page.at_css("body")
    expect(body.css("script")).to be_empty
    expect(phone.response.body).not_to match(/\sonclick=|\sonsubmit=|data-action=/)
    expect(Rails.application.importmap.packages.keys).to match_array(%w[application @hotwired/turbo-rails @hotwired/stimulus @hotwired/stimulus-loading])
  end

  it "sends a draft that names no legal choice, or a whole order, back to step 1 and echoes nothing (AC-2.11)" do
    [ "draft%5Bkind%5D=teleport", "draft%5Bkind%5D=move&draft%5Bto%5D=xyz", "draft%5Bkind%5D=support&draft%5Btarget%5D=zzz",
      "draft%5Bkind%5D=convoy", "draft%5Bbad%5D=1", "draft=text", "draft%5B%5D=a", "draft%5Bkind%5D%5B%5D=move" ].each do |query|
      phone.get "#{base}/lvp?#{query}"
      expect(phone.response).to have_http_status(:see_other), query
      expect(phone.response.location).to end_with("#{base}/lvp")
      %w[xyz teleport zzz text].each { |echoed| expect(phone.response.body).not_to include(echoed), "#{query} echoed #{echoed}" }
    end
  end

  it "gives the stranger response for a province that is not the seat's unit and for a phase that is not reachable (AC-2.12, AC-2.13)" do
    [ "par", "xyz", "LVP" ].each do |province|
      phone.get "#{base}/#{province}"
      expect(phone.response).to have_http_status(:not_found), province
    end
    phone.get "/games/#{id}/phases/2/orders/lvp" # a number above the latest phase: a page a reopening may have removed (spec 047 D7)
    expect(phone.response).to have_http_status(:see_other)
    expect(phone.response.location).to eq("http://www.example.com/games/#{id}")
    phone.get "/games/#{id}/phases/01/orders/lvp"
    expect(phone.response).to have_http_status(:not_found)
    expect(SavedOrder.count).to eq(0)
  end

  it "sends a revealed phase's step URL to that phase's results, before it looks at the province (spec 025 D5; AC-2.13 was a 409 page)" do
    created.session.post "/games/#{id}/host/phases/1/reveal"
    [ "#{base}/lvp", "#{base}/par", "#{base}/lvp?draft%5Bkind%5D=move" ].each do |path| # par is not the seat's unit: still the redirect
      phone.get path
      expect(phone.response).to have_http_status(:see_other), path
      expect(phone.response.headers["Location"]).to end_with("/games/#{id}/phases/1/results"), path
    end
  end

  it "carries no-store, the Turbo no-cache meta and no-referrer (AC-2.15, AC-3.7)" do
    phone.get "#{base}/lvp"
    expect(phone.response.headers["Cache-Control"]).to include("no-store")
    expect(phone.response.headers["Referrer-Policy"]).to eq("no-referrer")
    expect(page.at_css("meta[name='turbo-cache-control'][content='no-cache']")).to be_present
    expect(page.css("a[href]").map { |a| a["href"] }).to all(start_with("/")) # no link off the app
  end

  it "keeps a draft out of the logged request line, percent-encoded brackets included (AC-3.7)" do
    env = Rack::MockRequest.env_for("/x?draft%5Bto%5D=bel&draft%5Bkind%5D=move")
    request = ActionDispatch::Request.new(Rails.application.env_config.merge(env))
    expect(request.filtered_path).not_to include("bel")
    expect(request.filtered_path).not_to include("move")
  end

  # Spec 046 Story 2: the picker of a dislodged unit. England's army in LON was dislodged from YOR (WAL is its one way out), its
  # fleet in NTH was dislodged from NWG (it has several ways), and its army in EDI has no way out at all.
  describe "in a retreat phase (spec 046 AC-2.1 to AC-2.4, AC-5.2)" do
    let(:phase) { created.game.current_phase }
    let(:england) { created.game.seats.find_by(power: "england") }

    before do
      phase.update_columns(position: rules_position(
        units: [ [ :germany, :army, :yor ], [ :germany, :army, :cly ], [ :germany, :army, :lvp ], [ :germany, :army, :tyr ] ],
        phase: "retreat",
        dislodged: [ [ :england, :army, :lon, :yor ], [ :england, :fleet, :nth, :nwg ], [ :england, :army, :edi, :cly ], [ :austria, :army, :vie, :boh ] ]
      ))
    end

    it "offers Retreat and Disband to a unit with an option, and the unit's own words in the draft" do
      phone.get "#{base}/lon"
      expect(phone.response).to have_http_status(:ok)
      expect(choices.map { |li| li.text.squish }).to eq(%w[Retreat Disband])
      expect(page.at_css(".picker__draft").text.squish).to include("Army in London (LON)")
      expect(choices.last.at_css("form input[name='orders[lon]']")["value"]).to eq(json_of(rules_order(:disband, :england, :lon)))
    end

    it "lists exactly the destinations the engine gives, and saves a retreat from the row" do
      phone.get "#{base}/lon?draft%5Bkind%5D=retreat"
      expect(choices.map { |li| li.text.squish }).to eq([ "Wales (WAL)" ])
      form = choices.first.at_css("form")
      phone.put form["action"], params: { orders: { "lon" => form.at_css("input[name='orders[lon]']")["value"] } }
      expect(phone.response).to have_http_status(:see_other)
      expect(england.orders_for(phase.reload)["lon"].to_h).to include("type" => "retreat", "destination" => { "province" => "wal", "coast" => nil })
    end

    it "offers No order (disbands) once an order is saved, and the button clears it" do
      england.save_orders!(phase, { "lon" => json_of(rules_order(:disband, :england, :lon)) })
      phone.get "#{base}/lon"
      expect(choices.map { |li| li.text.squish }).to eq([ "Retreat", "Disband", "No order (disbands)" ])
      expect(choices.last.at_css("input[name='orders[lon]']")["value"]).to eq("")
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

    it "sends a draft that is not a retreat step back to step 1" do
      [ "draft%5Bkind%5D=move", "draft%5Bkind%5D=retreat&draft%5Bto%5D=xyz" ].each do |query|
        phone.get "#{base}/lon?#{query}"
        expect(phone.response).to have_http_status(:see_other), query
        expect(phone.response.location).to end_with("#{base}/lon")
      end
    end

    it "gives the Which coast? step of a fleet whose destination has two coasts" do
      phase.update_columns(position: rules_position(units: [ [ :germany, :fleet, :bre ] ], phase: "retreat", dislodged: [ [ :england, :fleet, :mao, :bre ] ]))
      phone.get "#{base}/mao?draft%5Bkind%5D=retreat&draft%5Bto%5D=spa"
      expect(phone.response).to have_http_status(:ok)
      expect(page.at_css("h1").text).to eq("Which coast?")
      expect(choices.map { |li| li.text.squish }).to eq([ "North coast (NC)", "South coast (SC)" ])
      expect(page.at_css(".app-actions a")["href"]).to eq("#{base}/mao?draft%5Bkind%5D=retreat")
    end
  end

  # Spec 046 Story 3: the picker of a home center to build on, and of a unit to disband. England owns LON, EDI, LVP and NWY and has three
  # units away from home, so it is owed one build and may build in any of its three home centers.
  describe "in an adjustment phase (spec 046 AC-3.2, AC-3.6, AC-5.2)" do
    let(:phase) { created.game.current_phase }
    let(:england) { created.game.seats.find_by(power: "england") }
    let(:away) { [ [ :england, :army, :yor ], [ :england, :army, :wal ], [ :england, :fleet, :nth ] ] }
    let(:owned) { { lon: :england, edi: :england, lvp: :england, nwy: :england } }

    before { phase.update_columns(position: rules_position(units: away, ownership: owned, phase: "adjustment", season: "fall")) }

    context "when a build is due" do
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
        form = choices.first.at_css("form")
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
