require "rails_helper"

# Passkey code stays in one model and one concern, so a later move to Rails' own passkeys is a contained change (spec 042 D13, AC-8.4).
RSpec.describe "The WebAuthn boundary" do
  root = Rails.root
  allowed = %w[ app/models/passkey.rb app/controllers/concerns/passkey_ceremonies.rb ]

  it "names the WebAuthn constant only in the Passkey model and the PasskeyCeremonies concern" do
    files = Dir[root.join("{app,lib,config}/**/*.{rb,rake,erb,yml}")].map { |path| Pathname(path).relative_path_from(root).to_s }
    offenders = files.select { |file| File.read(root.join(file)).match?(/\bWebAuthn\b/) } - allowed

    expect(offenders).to be_empty, "only #{allowed.join(' and ')} may name WebAuthn, not: #{offenders.join(', ')}"
    expect(allowed.map { |file| File.read(root.join(file)).match?(/\bWebAuthn\b/) }).to all(be(true))
  end

  it "adds the webauthn gem to the Gemfile, and no other gem for passkeys" do
    gemfile = File.read(root.join("Gemfile"))

    expect(gemfile).to match(/^gem "webauthn", "~> 3\.5"$/)
    expect(gemfile).not_to match(/^gem "(?:cbor|cose|webauthn-rails|devise-passkeys|passkeys)/)
  end
end
