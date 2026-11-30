require "spec_helper"
require_relative "../support/brand_icons"

# Spec 052 Story 6: the notice of the copies is kept in web/NOTICE, and the design system says where the icons come from.
RSpec.describe "The brand icons' notice and documentation" do
  web = File.expand_path("../..", __dir__)
  notice = File.read(File.join(web, "NOTICE")).gsub("(C)", "©").split.join(" ")
  doc = File.read(File.join(web, "docs/design-system.md"))

  it "names each copied file, its source, and CC BY-SA 4.0 with assets/LICENSE (AC-6.1)" do
    BrandIcons::NAMES.each { |name| expect(notice).to include(name) }
    expect(notice).to include("apple-touch-icon.png) are unchanged copies of the files in assets/brand/rails/public/")
    expect(notice).to include("in the repository root, kept byte for byte, and are CC BY-SA 4.0 (see assets/LICENSE)")
    expect(notice).to include("The unit and supply-center drawings inlined by the app are copies") # the earlier sentences stay
  end

  it "keeps the design-system section on the brand icons and the manifest (AC-6.4)" do
    expect(doc).to include("## Brand icons and the manifest")
    section = doc[/## Brand icons and the manifest.*?(?=\n## |\z)/m]
    [ "assets/brand/rails/public/", "never edited", "#22262B", "minimal-ui", "spec/assets/brand_icons_spec.rb", "spec/requests/manifest_spec.rb" ].each do |text|
      expect(section).to include(text)
    end
  end
end
