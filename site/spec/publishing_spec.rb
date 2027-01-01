RSpec.describe "what the build publishes" do
  let(:site) { BuiltSite.for(:shipped) }

  it "publishes exactly the files meant for visitors" do
    expect(site.paths).to eq(%w[
      404.html
      apple-touch-icon.png
      assets/brand/mark-tile.svg
      assets/brand/og-image-1200x630.png
      assets/brand/wordmark-on-dark.svg
      assets/brand/wordmark.svg
      assets/data/game.js
      assets/data/map.js
      assets/data/pieces.js
      assets/fonts/Fraunces.woff2
      assets/fonts/OFL.txt
      assets/site.css
      favicon.ico
      icon.svg
      index.html
    ])
  end
end
