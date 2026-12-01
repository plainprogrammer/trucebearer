require "rails_helper"

# Spec 049 AC-7.4, AC-7.3: who reads a flag's note, and what the flag code never names. A text scan is a tripwire, not a proof: review still
# matters.
RSpec.describe "Who reads a board flag's note" do
  root = Rails.root
  files = Dir.glob(root.join("app/**/*")).select { |path| File.file?(path) && !path.match?(/\.(png|svg|woff2?|ico)\z/) }
  text = ->(path) { File.binread(path).force_encoding("UTF-8").scrub }
  rel = ->(path) { path.delete_prefix("#{root}/") }
  code = ->(path) { text.call(path).lines.reject { |line| line.strip.start_with?("#") }.join.gsub(/<%#.*?%>/m, "") }

  it "reads it only in the model, Game, the controller and the two partials, with the style guide's samples as literals (AC-7.4)" do
    reading = /flag\.note\b|fields\[:note\]|\["note"\]/
    allowed = %w[app/models/board_flag.rb app/models/game.rb app/controllers/board_flags_controller.rb app/views/board_flags/_drift_flag.html.erb
                 app/views/board_flags/_check.html.erb app/helpers/styleguide_helper.rb]
    naming = files.select { |path| code.call(path).match?(reading) }.map(&rel)

    expect(naming - allowed).to be_empty, "reads a flag's note outside the allowed files: #{(naming - allowed).join(', ')}"
    expect(naming).to include("app/views/board_flags/_drift_flag.html.erb", "app/views/board_flags/_check.html.erb", "app/controllers/board_flags_controller.rb")
  end

  it "keeps the note out of the history reader and the reopening's snapshot (AC-6.3, AC-5.3)" do
    game_code = code.call(root.join("app/models/game.rb").to_s)
    reader = game_code[/def board_flag_history.*?\n  end/m].to_s
    snapshot = game_code[/"drift_flags" =>.*$/].to_s

    expect(reader).not_to be_empty
    expect(reader).not_to include("note")
    expect(snapshot).not_to be_empty
    expect(snapshot).not_to include("note")
  end

  it "reads no saved order or submitted state in the flag code, and names no gem class (AC-7.3: the gem boundary spec scans for those)" do
    flag_files = files.select { |path| rel.call(path).match?(%r{board_flag|board_check|board_flags/}) }

    expect(flag_files).not_to be_empty
    flag_files.each do |path|
      expect(code.call(path)).not_to match(/\.orders_for|Submission|submissions/), rel.call(path)
    end
  end

  it "sends nothing over the cable from the flag code (AC-7.2)" do
    flag_files = files.select { |path| rel.call(path).match?(%r{board_flag|board_flags/}) }

    flag_files.each { |path| expect(code.call(path)).not_to match(/broadcast|stream_from|turbo_stream_from/), rel.call(path) }
  end
end
