require "rails_helper"

# Issue #83: phone-width pictures of the style guide sections this pull request added or changed. Tagged media: true, so it runs only
# with MEDIA=1 (bin/pr-media --only spec/system/design_system_media_spec.rb <number>); a normal run and CI skip it.
RSpec.describe "Pull request media: the style guide at phone width", type: :system, media: true do
  # The claim card is the last of the game cards, and the absence note opens a result group: put those in the picture.
  FOCUS = { "game-card" => ".game-cards li:last-child", "results" => ".absence-note" }.freeze

  def show(component)
    selector = FOCUS.fetch(component, "section[data-component=#{component}]")
    execute_script("document.querySelector(#{selector.to_json}).scrollIntoView({ block: #{FOCUS.key?(component) ? "'center'" : "'start'"} })")
  end

  it "captures the sections that are new or changed" do
    with_viewport(360, 640) do
      visit "/styleguide"

      { "app-frame" => "style-guide-app-frame", "game-card" => "style-guide-game-card", "results" => "style-guide-results",
        "choice" => "style-guide-choices", "field" => "style-guide-fields" }.each do |component, name|
        show(component)
        media.screenshot(name)
      end
    end
  end
end
