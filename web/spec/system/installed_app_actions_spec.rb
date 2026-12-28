require "rails_helper"
require_relative "../support/rules_helpers"

# Every unit row of the order screen can be scrolled clear of the action area, in a browser tab, where the area sticks, and in
# an installed web app, where it does not (docs/design-system.md, "Stylesheet rules"). The browser here is headless Chrome: it
# cannot report a display mode other than a tab's, so the installed examples switch the stylesheets' own display-mode rules
# on, and nothing here runs the iPhone engine, where a stuck area can come unstuck.
RSpec.describe "Order rows and the action area", type: :system do
  include RulesHelpers

  provinces = %w[bar bla bot gal nwy rum war mos stp sev ukr lvn fin sil boh bud vie]
  fleets = %w[bar bla bot]
  # An iPhone 16 Pro's width and a common height, and a shorter phone.
  viewports = [ [ 390, 844 ], [ 390, 664 ] ]

  def open_orders(provinces, fleets)
    started = Game.start!(host: host_account, power: "england")
    units = provinces.map { |province| [ :russia, fleets.include?(province) ? :fleet : :army, province ] }
    started.game.open_phase.update_columns(position: rules_position(units: units, season: "fall", year: 1902))
    token = started.game.take_seat!("russia").last
    visit "/games/#{started.game.public_id}/seat-link?token=#{token}"
    visit "/games/#{started.game.public_id}/phases/1/orders"
    expect(page).to have_css("a.unit-row", count: provinces.size)
  end

  # Makes every display-mode media rule of the loaded stylesheets apply, and returns their conditions. It takes each such
  # rule to be one for an installed app: a rule for a browser tab would be switched on with them.
  def switch_on_installed_rules
    evaluate_script(<<~JS)
      (() => {
        const found = [];
        const walk = (rules) => Array.from(rules).forEach((rule) => {
          if (rule.media && rule.media.mediaText.includes("display-mode")) found.push(rule);
          if (rule.cssRules) walk(rule.cssRules);
        });
        Array.from(document.styleSheets).forEach((sheet) => walk(sheet.cssRules));
        return found.map((rule) => { const condition = rule.media.mediaText; rule.media.mediaText = "all"; return condition; });
      })()
    JS
  end

  def frame
    evaluate_script(<<~JS)
      (() => {
        const area = document.querySelector(".app-actions");
        const rect = area.getBoundingClientRect();
        return { position: getComputedStyle(area).position, top: rect.top, bottom: rect.bottom, inner: window.innerHeight,
                 padding: parseFloat(getComputedStyle(document.documentElement).scrollPaddingBottom),
                 scrolls: document.documentElement.scrollHeight > window.innerHeight };
      })()
    JS
  end

  def scroll_to_end = execute_script("window.scrollTo(0, document.documentElement.scrollHeight)")

  # The rows that the action area is drawn over, at the present scroll position.
  def covered_rows
    evaluate_script(<<~JS)
      (() => {
        const area = document.querySelector(".app-actions").getBoundingClientRect();
        return Array.from(document.querySelectorAll("a.unit-row")).map((row, index) => [ index, row.getBoundingClientRect() ])
          .filter(([ , row ]) => row.bottom > area.top + 0.5 && row.top < area.bottom - 0.5)
          .map(([ index ]) => index);
      })()
    JS
  end

  # Scrolls each row in turn to the lowest place it can be seen, just above a stuck area or at the viewport's bottom edge
  # otherwise, and returns the rows that are not whole and uncovered there.
  def rows_not_reachable
    evaluate_script(<<~JS)
      (() => {
        const area = document.querySelector(".app-actions");
        const stuck = getComputedStyle(area).position === "sticky";
        return Array.from(document.querySelectorAll("a.unit-row")).map((row, index) => {
          const edge = stuck ? area.getBoundingClientRect().top : window.innerHeight;
          window.scrollBy(0, row.getBoundingClientRect().bottom - edge);
          const rect = row.getBoundingClientRect();
          const bar = area.getBoundingClientRect();
          const whole = rect.top >= -0.5 && rect.bottom <= window.innerHeight + 0.5;
          const covered = rect.bottom > bar.top + 0.5 && rect.top < bar.bottom - 0.5;
          return whole && !covered ? null : index;
        }).filter((index) => index !== null);
      })()
    JS
  end

  viewports.each do |width, height|
    it "keeps every row reachable above the stuck area in a browser tab at #{width} by #{height}" do
      with_viewport(width, height) do
        [ 1, 6, 7, 8, 9, 10, 17 ].each do |count|
          open_orders(provinces.first(count), fleets)
          label = "#{count} units"

          at_top = frame
          expect(at_top["position"]).to eq("sticky"), label
          expect(at_top["bottom"]).to be_within(0.5).of(at_top["inner"]), label

          scroll_to_end
          at_end = frame
          last = evaluate_script("Array.from(document.querySelectorAll('a.unit-row')).at(-1).getBoundingClientRect().bottom")
          expect(last).to be <= at_end["top"] + 0.5, label
          expect(at_end["bottom"]).to be_within(0.5).of(at_end["inner"]), label
          expect(rows_not_reachable).to be_empty, label
        end
      end
    end

    it "does not stick the area over the rows in an installed web app at #{width} by #{height}" do
      with_viewport(width, height) do
        [ 1, 7, 17 ].each do |count|
          open_orders(provinces.first(count), fleets)
          label = "#{count} units"
          conditions = switch_on_installed_rules
          expect(conditions.join(" ")).to include("display-mode: minimal-ui", "display-mode: standalone"), label

          at_top = frame
          expect(at_top["position"]).to eq("static"), label
          expect(at_top["padding"]).to be < 100, label
          expect(covered_rows).to be_empty, label

          scroll_to_end
          at_end = frame
          expect(covered_rows).to be_empty, label
          expect(at_end["bottom"]).to be <= at_end["inner"] + 0.5, label
          expect(at_end["bottom"]).to be_within(0.5).of(at_end["inner"]), label if at_end["scrolls"]
          expect(rows_not_reachable).to be_empty, label
        end
      end
    end
  end
end
