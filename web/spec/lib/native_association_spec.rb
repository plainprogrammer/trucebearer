require "rails_helper"

RSpec.describe NativeAssociation do
  let(:good) { "ABCDE12345.app.trucebearer.ios" }
  def env(value) = { "TRUCEBEARER_IOS_APP_ID" => value }

  describe ".ios_app_id" do
    it "is nil when the setting is unset, empty or only whitespace" do
      [ {}, env(""), env("   \n") ].each { |given| expect(described_class.ios_app_id(given)).to be_nil, given.inspect }
    end

    it "returns a team ID and a bundle identifier, with surrounding whitespace removed" do
      expect(described_class.ios_app_id(env(" #{good} "))).to eq(good)
      expect(described_class.ios_app_id(env("0123456789.a-b.c9"))).to eq("0123456789.a-b.c9")
    end

    it "refuses any other value, naming the setting and showing the form" do
      bad = [ "ABCDE12345", "abcde12345.app.x", "ABCDE1234.app.x", "ABCDE123456.app.x", "ABCDE12345.", "ABCDE12345..x",
              "ABCDE12345.app.", "ABCDE12345.app x", "\"#{good}\"", "'#{good}'", "ABCDE12345.app_x", "ABCDE12345.#{good}\n#{good}" ]
      bad.each do |value|
        expect { described_class.ios_app_id(env(value)) }
          .to raise_error(ArgumentError, /TRUCEBEARER_IOS_APP_ID.*ABCDE12345\.app\.trucebearer\.ios/), value.inspect
      end
    end
  end

  describe ".ios_shell?" do
    it "is true only for an agent that carries the Hotwire Native iOS token" do
      expect(described_class.ios_shell?(NativeAgents::IOS)).to be(true)
      [ NativeAgents::ANDROID, NativeAgents::LEGACY, NativeAgents::CHROME, "Hotwire Native", "Turbo Native", "", nil ].each do |agent|
        expect(described_class.ios_shell?(agent)).to be(false), agent.inspect
      end
    end
  end

  describe ".passkeys_offered_to_shell?" do
    it "is true for an iOS shell exactly when the setting is set" do
      expect(described_class.passkeys_offered_to_shell?(NativeAgents::IOS, env(good))).to be(true)
      expect(described_class.passkeys_offered_to_shell?(NativeAgents::IOS, env(""))).to be(false)
      expect(described_class.passkeys_offered_to_shell?(NativeAgents::IOS, {})).to be(false)
    end

    it "is false for every other shell, whatever the setting" do
      [ NativeAgents::ANDROID, NativeAgents::LEGACY, "Hotwire Native" ].each do |agent|
        expect(described_class.passkeys_offered_to_shell?(agent, env(good))).to be(false), agent
      end
    end
  end

  describe ".ios_association" do
    it "names the app for passkeys and for every link, and nothing else" do
      expect(described_class.ios_association(good)).to eq(
        "applinks" => { "details" => [ { "appIDs" => [ good ], "components" => [ { "/" => "*" } ] } ] },
        "webcredentials" => { "apps" => [ good ] }
      )
    end
  end

  describe "the boot check" do
    it "stops the app on a malformed value, and passes on a good or an unset one" do
      initializer = Rails.root.join("config/initializers/native_association.rb")

      with_env("TRUCEBEARER_IOS_APP_ID" => "nope") do
        expect { load initializer }.to raise_error(ArgumentError, /TRUCEBEARER_IOS_APP_ID/)
      end
      with_env("TRUCEBEARER_IOS_APP_ID" => good) { expect { load initializer }.not_to raise_error }
      with_env({}) { expect { load initializer }.not_to raise_error }
    end
  end
end
