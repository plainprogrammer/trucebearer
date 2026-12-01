require "spec_helper"

# Spec 050 AC-7.3: who may name the draw record, and who may call the results broadcast. A text scan is a tripwire, not a proof: review still
# matters. The list is the one place the allowed files are named. The views and helpers that read a draw do so through methods of Game
# (`game.draw`), so none names the constant.
RSpec.describe "The draw boundary" do
  root = File.expand_path("../..", __dir__)
  files = Dir.glob(File.join(root, "{app,lib,db,config}/**/*")).select { |path| File.file?(path) && !path.end_with?(".enc") && !path.match?(/\.(png|svg|woff2?|ico)\z/) }
  text = ->(path) { File.binread(path).force_encoding("UTF-8").scrub }
  naming = ->(pattern) { files.select { |path| text.call(path).match?(pattern) }.map { |path| path.delete_prefix("#{root}/") } }

  constant = /\bDraw(?:\.|::|\s*<)/ # a use of the constant, never the word at the end of a sentence in a view

  allowed = %w[
    app/models/draw.rb app/models/game.rb
    app/controllers/draws_controller.rb
    db/schema.rb db/migrate/20261201150000_create_draws.rb
  ]

  it "matches a use of the constant and not the word in text or the controller's name (a control for the pattern)" do
    expect("Draw.joins(:phase)").to match(constant)
    expect("class Draw < ApplicationRecord").to match(constant)
    expect("rescue Game::DrawRefused").not_to match(constant)
    expect("class DrawsController < ApplicationController").not_to match(constant)
    expect("Declare a draw").not_to match(constant)
  end

  it "names the Draw constant only in the allowed files (AC-7.3)" do
    outside = naming.call(constant) - allowed

    expect(outside).to be_empty, "names the draw record outside the boundary: #{outside.join(', ')}"
    expect(naming.call(constant)).to include("app/models/draw.rb", "app/models/game.rb") # the controller and the schema are allowed above, not required
  end

  it "keeps the constant out of every view and helper, which read a draw through Game (AC-7.3)" do
    used = naming.call(constant).select { |path| path.match?(%r{\Aapp/(views|helpers)/}) }

    expect(used).to be_empty, "names the Draw constant in a view or helper: #{used.join(', ')}"
  end

  it "keeps the record free of orders (the record has none)" do
    expect(text.call(File.join(root, "app/models/draw.rb"))).not_to match(/saved_order|SavedOrder|orders_for/i)
    expect(File.read(File.join(root, "app/models/game.rb"))).not_to match(/through:\s*:?draws/)
  end

  it "calls broadcast_results_refresh only from game.rb (its definition, the reopening and the draw) and phase.rb (the reveal) (spec 025 AC-4.6)" do
    expect(naming.call(/broadcast_results_refresh/)).to match_array(%w[app/models/game.rb app/models/phase.rb])
  end
end
