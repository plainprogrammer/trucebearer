RSpec.describe "what the build publishes" do
  let(:site) { BuiltSite.for(:shipped) }

  it "publishes exactly the files meant for visitors" do
    expect(site.paths).to eq(%w[index.html])
  end
end
