RSpec.describe "what the build publishes" do
  let(:site) { BuiltSite.for(:shipped) }

  it "publishes exactly the files meant for visitors" do
    expect(site.paths).to eq(%w[
      404.html
      apple-touch-icon.png
      assets/brand/mark-tile.svg
      assets/brand/og-image-1200x630.png
      assets/brand/wordmark-on-dark.svg
      assets/css/base.css
      assets/css/demo.css
      assets/css/home.css
      assets/css/missing.css
      assets/css/noscript.css
      assets/css/titled.css
      assets/data/game.js
      assets/data/map.js
      assets/data/pieces.js
      assets/fonts/Fraunces.woff2
      assets/fonts/IBMPlexMono-Medium-Latin1.woff2
      assets/fonts/OFL-IBM-Plex-Mono.txt
      assets/fonts/OFL.txt
      assets/js/LICENSE.txt
      assets/js/TABLER-LICENSE.txt
      assets/js/demo-phone.js
      assets/js/demo-scenes.js
      assets/js/demo-screens.js
      assets/js/home.js
      assets/js/map.js
      favicon.ico
      icon.svg
      index.html
      privacy.html
      terms.html
    ])
  end
end
