require "spec_helper"

# Spec 047 AC-3.10, AC-5.5: who may name the reopening record, and who may read the table. A text scan is a tripwire, not a proof: review still
# matters. The list is the one place the allowed files are named.
RSpec.describe "The reopening boundary" do
  root = File.expand_path("../..", __dir__)
  files = Dir.glob(File.join(root, "{app,lib,db,config}/**/*")).select { |path| File.file?(path) && !path.end_with?(".enc") && !path.match?(/\.(png|svg|woff2?|ico)\z/) }
  text = ->(path) { File.binread(path).force_encoding("UTF-8").scrub }
  naming = ->(pattern) { files.select { |path| text.call(path).match?(pattern) }.map { |path| path.delete_prefix("#{root}/") } }

  constant = /\bReopening(?:\.|::|\s*<)/ # a use of the constant, never the word in text

  allowed = %w[
    app/models/reopening.rb app/models/game.rb app/models/phase.rb app/models/phase_results.rb app/models/step_in.rb
    app/controllers/reopenings_controller.rb app/controllers/results_controller.rb app/controllers/host_results_controller.rb
    config/routes.rb app/views/games/show.html.erb app/views/seat_orders/show.html.erb app/views/hosts/show.html.erb
    app/views/step_ins/_history.html.erb app/views/reopenings/_notice.html.erb app/views/reopenings/show.html.erb
    app/helpers/reopenings_helper.rb app/helpers/changed_marker_helper.rb app/controllers/concerns/order_screen.rb
    db/schema.rb db/migrate/20261201120000_create_reopenings.rb
  ]

  it "matches a use of the constant and not the word in text (a control for the pattern)" do
    expect("Reopening.joins(:phase)").to match(constant)
    expect("class Reopening < ApplicationRecord").to match(constant)
    expect("Reopening takes back the reveal.").not_to match(constant)
  end

  it "names the Reopening constant and the table only in the allowed files (AC-3.10)" do
    outside = naming.call(Regexp.union(constant, /\breopenings\b/, /reopening_history/)) - allowed

    expect(outside).to be_empty, "names the reopening record outside the boundary: #{outside.join(', ')}"
    expect(naming.call(constant)).to include("app/models/reopening.rb", "app/models/game.rb")
  end

  it "keeps the record free of orders, and the constant out of every view, controller and helper but the listed ones (AC-5.5)" do
    expect(text.call(File.join(root, "app/models/reopening.rb"))).not_to match(/saved_order|SavedOrder|orders_for/i)
    expect(File.read(File.join(root, "app/models/game.rb"))).not_to match(/through:\s*:?reopenings/)
    used = naming.call(constant).select { |path| path.match?(%r{\Aapp/(views|controllers|helpers)/}) }

    expect(used).to be_empty, "names the Reopening constant in a view, controller or helper: #{used.join(', ')}"
  end

  it "says only `changed-marker` is written by its partial (AC-6.5)" do
    writers = naming.call(/class="[^"]*changed-marker/)

    expect(writers).to eq([ "app/views/results/_changed_marker.html.erb" ])
  end
end
