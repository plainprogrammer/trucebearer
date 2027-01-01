require "rails_helper"

# Every stream element is drawn in the layout's one container, where a morph never moves it
# (docs/behavior/live-updates.md, "Where the stream elements sit"). A text scan is a tripwire, not a proof: review still matters.
RSpec.describe "Where a page draws its stream elements" do
  root = Rails.root
  files = Dir.glob(root.join("app/{controllers,helpers,views}/**/*")).select { |path| File.file?(path) }
  rel = ->(path) { path.delete_prefix("#{root}/") }
  code = ->(path) { File.read(path, encoding: "UTF-8").gsub(/<%#.*?%>/m, "").lines.reject { |line| line.strip.start_with?("#") }.join }

  # The one shape allowed: handed to the layout's container, with an id of its own. The id keeps a morph from turning one stream's
  # element into another's.
  contained = /content_for :live_streams, turbo_stream_from\(.*\bid: "[a-z-]+-stream"\)/

  # One check, run on the real files and on broken copies, so a guard that cannot fail would show.
  stray = ->(source) { source.lines.grep(/turbo_stream_from|turbo-cable-stream-source/).reject { |line| line.match?(contained) } }

  it "draws every stream element into the layout's container, each with an id" do
    drawing = files.select { |path| code.call(path).match?(/turbo_stream_from|turbo-cable-stream-source/) }

    expect(drawing.map(&rel)).to include("app/views/results/_live.html.erb", "app/views/phases/_status.html.erb", "app/views/hosts/show.html.erb")
    drawing.each { |path| expect(stray.call(code.call(path))).to be_empty, rel.call(path) }
  end

  it "finds an element drawn in place, one with no id, and a tag written by hand" do
    expect(stray.call(%(<%= turbo_stream_from :results, game %>\n))).not_to be_empty
    expect(stray.call(%(<% content_for :live_streams, turbo_stream_from(:results, game) %>\n))).not_to be_empty
    expect(stray.call(%(<turbo-cable-stream-source channel="X"></turbo-cable-stream-source>\n))).not_to be_empty
  end

  it "uses each id once, so no two elements share one" do
    ids = files.flat_map { |path| code.call(path).scan(/turbo_stream_from\(.*\bid: "([^"]+)"/) }.flatten

    expect(ids.size).to be >= 3
    expect(ids).to eq(ids.uniq)
  end

  # A page drawn without the container would draw no stream element and lose its live updates without a sound.
  it "puts the container first in the body of every page layout, with nothing between the streams" do
    layouts = Dir.glob(root.join("app/views/layouts/*.html.erb")).reject { |path| File.basename(path) == "mailer.html.erb" }

    expect(layouts.map(&rel)).to eq([ "app/views/layouts/application.html.erb" ])
    layouts.each do |path|
      expect(code.call(path)).to match(%r{<body[^>]*>\s*<div id="live-streams" hidden><%= yield :live_streams %></div>}), rel.call(path)
    end
  end

  it "draws no page with another layout, none at all, or a variant of its own" do
    controllers = files.select { |path| rel.call(path).start_with?("app/controllers/") }

    controllers.each { |path| expect(code.call(path)).not_to match(/^\s*layout\b|\blayout:|request\.variant/), rel.call(path) }
    expect(files.map(&rel).grep(/\.html\+/)).to be_empty
  end

  it "has no stream element on the static error pages" do
    pages = Dir.glob(root.join("public/*.html"))

    expect(pages).not_to be_empty
    pages.each { |path| expect(File.read(path)).not_to include("turbo-cable-stream-source"), rel.call(path) }
  end
end
