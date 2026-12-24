RSpec.describe "the locked gems" do
  # The Gemfile overrides em-websocket out of jekyll (README.md, "Live reload").
  # A locked gem is a line indented four spaces; jekyll's published dependency
  # on em-websocket stays in the lockfile, indented six.
  it "leave out live reload's server and the extension it has to compile" do
    lock = File.read(File.expand_path("../Gemfile.lock", __dir__))

    expect(lock.scan(/^ {4}(em-websocket|eventmachine) \(/).flatten).to eq([])
  end
end
