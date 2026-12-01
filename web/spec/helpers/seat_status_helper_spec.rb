require "rails_helper"

# Spec 024 D6, FR-1: the status list, its live region and its rows.
RSpec.describe SeatStatusHelper, type: :helper do
  let(:statuses) do
    RulesEngine.powers.map { |power| Phase::Status.new(power: power.id.to_s, submitted: power.id.to_s == "england") }
  end

  def page(html) = Nokogiri::HTML5.fragment(html)

  it "writes a persistent polite live list with seven rows in power order" do
    list = page(helper.seat_status(statuses)).at_css("ul")

    expect(list[:id]).to eq("seat-status")
    expect(list[:class]).to eq("seat-status")
    expect(list["aria-live"]).to eq("polite")
    expect(list["role"]).to be_nil
    expect(list.css("> li").map { |row| row["data-power"] }).to eq(statuses.map(&:power))
  end

  it "gives each row the power's badge and its state in words" do
    rows = page(helper.seat_status(statuses)).css("li.seat-status__row")
    england = rows.find { |row| row["data-power"] == "england" }
    france = rows.find { |row| row["data-power"] == "france" }

    expect(england.at_css(".power-badge--england").text).to eq("England")
    expect(england.at_css(".seat-status__state").text).to eq("Submitted")
    expect(france.at_css(".seat-status__state").text).to eq("Not submitted")
    expect(rows.map { |row| row.element_children.size }.uniq).to eq([ 2 ])
  end

  it "reads \"Nothing to do\" for an idle power, in words alone, beside the other two states (spec 046 D7)" do
    mixed = [ Phase::Status.new(power: "austria", submitted: false, idle: true), Phase::Status.new(power: "england", submitted: true),
              Phase::Status.new(power: "france", submitted: false), Phase::Status.new(power: "germany", submitted: true, idle: true) ]
    rows = page(helper.seat_status(mixed)).css("li.seat-status__row")
    states = rows.to_h { |row| [ row["data-power"], row.at_css(".seat-status__state") ] }

    expect(states.values.map(&:text)).to eq([ "Nothing to do", "Submitted", "Not submitted", "Nothing to do" ])
    expect(states.fetch("austria").element_children).to be_empty
    expect(states.fetch("england").element_children.size).to eq(1)
    expect(rows.map { |row| row.element_children.size }.uniq).to eq([ 2 ])
  end

  it "reads \"Absent\" for a power nobody holds, with its glyph and class, in the order of idle, submitted, absent, not submitted (spec 048 D3)" do
    mixed = [ Phase::Status.new(power: "austria", submitted: false, idle: true, absent: true), Phase::Status.new(power: "england", submitted: true, absent: true),
              Phase::Status.new(power: "france", submitted: false, absent: true), Phase::Status.new(power: "germany", submitted: false) ]
    states = page(helper.seat_status(mixed)).css("li.seat-status__row").map { |row| row.at_css(".seat-status__state") }

    expect(states.map(&:text)).to eq([ "Nothing to do", "Submitted", "Absent", "Not submitted" ])
    expect(states.map { |state| state["class"] }).to eq([ "seat-status__state", "seat-status__state", "seat-status__state seat-status__absent", "seat-status__state" ])
    expect(states[2].element_children.map { |node| node["class"].split.last }).to eq([ "glyph--absent" ])
    expect(states.map { |state| state.element_children.size }).to eq([ 0, 1, 1, 1 ])
  end

  it "defaults absent to false, so a status built as before is as before (spec 048)" do
    expect(Phase::Status.new(power: "england", submitted: false).absent).to be(false)
    expect(Phase::Status.new(power: "england", submitted: false, absent: true).absent).to be(true)
  end

  it "takes the id from the caller, so a page can show several lists" do
    expect(page(helper.seat_status(statuses, id: "sample-2")).at_css("ul")[:id]).to eq("sample-2")
  end

  it "renders the same rows as the partial a stream message uses" do
    inner = page(helper.seat_status(statuses)).at_css("ul").inner_html
    partial = ApplicationController.render(partial: "shared/seat_status", locals: { statuses: statuses })

    expect(inner.gsub(/\s+/, " ").strip).to eq(partial.gsub(/\s+/, " ").strip)
  end
end
