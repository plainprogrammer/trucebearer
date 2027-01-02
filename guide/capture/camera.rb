# Records phone-width stills of real app screens, and where each tap lands, for the compositor (guide/capture/compose.rb).
# guide/capture/bin/film runs the scenes from web/ with GUIDE_OUT set; see guide/README.md.
require "json"
require "fileutils"

module Guide
  W = 390
  H = 844
  DSF = 2

  # A fixed port, so the address on screen is predictable; snap() rewrites it to a demo address before each still.
  DEMO_ADDRESS_JS = <<~JS
    (function () {
      var walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
      var n; while ((n = walker.nextNode())) {
        if (n.nodeValue.indexOf("127.0.0.1:45678") !== -1) n.nodeValue = n.nodeValue.split("http://127.0.0.1:45678").join("https://play.example.org").split("127.0.0.1:45678").join("play.example.org");
      }
    })();
  JS

  # Phone viewport at device scale 2 so stills are sharp. Call once in each Capybara session before visiting.
  def phone!
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: W, height: H, deviceScaleFactor: DSF, mobile: false)
  end

  def camera(scene) = Camera.new(self, scene)

  # Takes every power but England, the host's, and returns each one's [seat, token]. With a power untaken, the first turn
  # never says that everyone has submitted.
  def fill_table!(game) = %w[austria france germany italy russia turkey].to_h { |power| [ power, game.take_seat!(power) ] }

  class Camera
    def initialize(test, scene)
      @t = test
      @scene = scene
      @dir = File.join(ENV.fetch("GUIDE_OUT"), scene)
      FileUtils.rm_rf(@dir)
      FileUtils.mkdir_p(@dir)
      @steps = []
    end

    # A still of the current session's viewport.
    def shot(caption, hold: 1.8, scroll_to: nil)
      if scroll_to
        @t.page.execute_script("arguments[0].scrollIntoView({block: 'center'})", scroll_to)
      end
      record(caption, nil, hold)
    end

    # A still with a tap marked on the element, then the block performs the tap.
    def tap(element, caption, hold: 1.2)
      @t.page.execute_script("arguments[0].scrollIntoView({block: 'center'})", element)
      sleep 0.15
      rect = @t.page.evaluate_script("(function(e){ var r = e.getBoundingClientRect(); return {x: r.left, y: r.top, w: r.width, h: r.height}; })(arguments[0])", element)
      record(caption, rect.transform_values { |v| (v * DSF).round }, hold)
      yield if block_given?
    end

    # Two phones side by side: each entry is [session_name, caption-less still]. Caption applies to the pair.
    def pair(caption, left:, right:, hold: 2.2)
      files = [ left, right ].map.with_index do |session, i|
        Capybara.using_session(session) { snap("%02d-%d" % [ @steps.size, i ]) }
      end
      @steps << { "frames" => files, "caption" => caption, "tap" => nil, "hold" => hold }
      save!
    end

    def save!
      File.write(File.join(@dir, "timeline.json"), JSON.pretty_generate({ "scene" => @scene, "steps" => @steps }))
    end

    private

    def record(caption, tap, hold)
      file = snap("%02d" % @steps.size)
      @steps << { "frames" => [ file ], "caption" => caption, "tap" => tap, "hold" => hold }
      save!
    end

    def snap(name)
      @t.page.execute_script(DEMO_ADDRESS_JS)
      sleep 0.25 # let transitions (under 150 ms) and the Turbo progress bar settle
      file = "#{name}.png"
      @t.page.driver.browser.save_screenshot(File.join(@dir, file))
      file
    end
  end
end

RSpec.configure { |c| c.include Guide, type: :system }

Capybara.server_port = 45678
