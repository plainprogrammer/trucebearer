require "rails_helper"

# Spec 051 D7, AC-4.6: the license map on the About page says only what the two notice files say. The root NOTICE is outside the app's
# folder, so this is a repository spec (it reads ../NOTICE the way spec/assets/icons_spec.rb reads ../assets). A root-only pull request
# does not run the web specs, so a later change to the root file is caught by the next web pull request.
RSpec.describe "The license map against the notice files" do
  normalize = ->(text) { text.gsub("(C)", "©").split.join(" ") }
  let(:web_notice) { normalize.call(File.read(Rails.root.join("NOTICE"))) }
  let(:root_notice) { normalize.call(File.read(Rails.root.join("../NOTICE"))) }
  let(:both) { "#{web_notice} #{root_notice}" }

  it "names each license in the file that names it" do
    expect(root_notice).to include("AGPL-3.0-or-later")
    expect(root_notice).to include("CC BY-SA 4.0")
    expect(web_notice).to include("SIL Open Font License 1.1")
    expect(root_notice).to include("SIL Open Font License 1.1")
    expect(web_notice).to include("MIT License") # the glyphs (spec 082); the root file's line is repository Issue #140
  end

  it "names each holder and year in one of the two files" do
    expect(both).to include("© 2026 James Thompson")
    expect(both).to include("© 2017 IBM Corp.")
    expect(both).to include("© The Fraunces Project Authors")
    expect(web_notice).to include("© 2020-2026 Paweł Kuna")
  end

  it "has a row of the page for each of those, with the same strings (AC-4.6)" do
    licenses = AboutHelper::LICENSES.map { |_, license, _| license }.join(" ")

    [ "AGPL-3.0-or-later", "CC BY-SA 4.0", "SIL Open Font License 1.1", "© 2026 James Thompson", "© 2017 IBM Corp.", "© The Fraunces Project Authors",
       "MIT License", "© 2020-2026 Paweł Kuna" ].each do |text|
      expect(licenses).to include(text)
      expect(both).to include(text)
    end
  end
end
