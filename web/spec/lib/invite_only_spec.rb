require "rails_helper"

RSpec.describe InviteOnly do
  def on(value) = InviteOnly.on?(value.nil? ? {} : { InviteOnly::VARIABLE => value })

  it "reads the setting" do
    [ nil, "", "  ", "false", "0", "no", "OFF" ].each { |value| expect(on(value)).to be(false), value.inspect }
    [ "true", " 1 ", "Yes", "ON" ].each { |value| expect(on(value)).to be(true), value.inspect }
  end

  it "refuses a value it does not know" do
    expect { on("ture") }.to raise_error(ArgumentError, /TRUCEBEARER_INVITE_ONLY.*ture/)
  end
end
