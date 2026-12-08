require "rails_helper"

# The pattern list and the storing rules of the return piece, with no controller or request.
RSpec.describe SignInReturn do
  include ActiveSupport::Testing::TimeHelpers

  let(:id) { "abcdefghijkl" }

  # Just enough of a controller: a cookie jar that records what is written, and the concern's private methods made callable.
  let(:host_class) do
    Class.new do
      include SignInReturn

      attr_reader :cookies

      def initialize = @cookies = Struct.new(:encrypted).new({})
      public :store_return
    end
  end
  let(:host) { host_class.new }

  describe ".return_path?" do
    it "accepts the claim path with and without a token, and a game's own page" do
      [ "/games/#{id}/host-link", "/games/#{id}/host-link?token=#{'a' * 32}", "/games/#{id}/host-link?token=a",
        "/games/#{id}/host-link?token=#{'Az09_-' * 10}1234", "/games/#{id}", "/games/AB12cd34EF56" ].each do |path|
        expect(described_class.return_path?(path)).to be(true), path.inspect
      end
    end

    it "accepts /account, and only that whole path" do
      expect(described_class.return_path?("/account")).to be(true)
      [ "/account/", "/account?x=1", "/account\n", "/account/passkeys/new", "/accounts", "//account", "/account#x" ].each do |path|
        expect(described_class.return_path?(path)).to be(false), path.inspect
      end
    end

    it "accepts /games/new, and only that whole path" do
      expect(described_class.return_path?("/games/new")).to be(true)
      [ "/games/new/", "/games/new?x=1", "/games/new\n", "/games/new/host-link", "//games/new", "/games/new#x", "/games/news" ].each do |path|
        expect(described_class.return_path?(path)).to be(false), path.inspect
      end
    end

    it "refuses everything else, whole" do
      [ "//evil.example/", "https://evil.example/", "/", "", "/games/zzzzzzzzzzzz/host", "/games/#{id}/", "/games/#{id}?x=1",
        "/games/#{id}/host-link?x=1", "/games/#{id}/host-link?token=", "/games/#{id}/host-link?token=#{'a' * 65}",
        "/games/#{id}/host-link?token=a&x=1", "/games/#{id}/host-link?token=a%0a", "/games/#{id}/host-link/extra",
        "/games/#{id}\n", "/games/#{id}/host-link\n", "/games/#{id}/host-link?token=abc\n", "/games/abcdefghijklm",
        "/games/abcdefghijk", "/games/abcdefghijk-/host-link", "/games/#{id}/host", "/other/games/#{id}", nil, 12, [ "/games/#{id}" ] ].each do |path|
        expect(described_class.return_path?(path)).to be(false), path.inspect
      end
    end

    it "accepts the path of a further target registered in a spec, and still the real ones" do
      stub_const("SignInReturn::TARGETS", SignInReturn::TARGETS.merge(other: %r{\A/other\z}))

      expect(described_class.return_path?("/other")).to be(true)
      expect(described_class.return_path?("/games/#{id}")).to be(true)
      expect(described_class.return_path?("/games/#{id}/host-link")).to be(true)
      expect(described_class.return_path?("/another")).to be(false)
    end
  end

  describe "#store_return" do
    it "stores a path that matches a target, encrypted-cookie style, with the cookie's attributes" do
      travel_to(Time.zone.local(2026, 12, 1, 12)) do
        host.store_return("/games/#{id}/host-link?token=#{'a' * 32}")
      end

      stored = host.cookies.encrypted[:sign_in_return]
      expect(stored).to include(value: "/games/#{id}/host-link?token=#{'a' * 32}", httponly: true, same_site: :lax, expires: Time.zone.local(2026, 12, 1, 12, 30))
      expect(stored[:secure]).to be(false)
    end

    it "is secure under force_ssl" do
      allow(Rails.configuration).to receive(:force_ssl).and_return(true)
      host.store_return("/games/#{id}")

      expect(host.cookies.encrypted[:sign_in_return][:secure]).to be(true)
    end

    it "stores nothing for a path no target matches" do
      [ "//evil.example/", "/games/#{id}/host", "/games/#{id}?x=1", nil ].each { |path| host.store_return(path) }

      expect(host.cookies.encrypted).to be_empty
    end

    it "stores the path of a further registered target, and refuses it again once the registration is gone" do
      stub_const("SignInReturn::TARGETS", SignInReturn::TARGETS.merge(other: %r{\A/other\z}))
      host.store_return("/other")
      expect(host.cookies.encrypted[:sign_in_return][:value]).to eq("/other")

      stub_const("SignInReturn::TARGETS", SignInReturn::TARGETS.except(:other))
      refusing = host_class.new
      refusing.store_return("/other")
      expect(refusing.cookies.encrypted).to be_empty
    end
  end
end
