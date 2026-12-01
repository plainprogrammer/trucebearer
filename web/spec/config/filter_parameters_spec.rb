require "rails_helper"

RSpec.describe "The log filter" do
  it "hides the passphrase and the token (spec 021 FR-2)" do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
    filtered = filter.filter({ "passphrase" => "x", "token" => "y", "power" => "england" })

    expect(filtered).to eq({ "passphrase" => "[FILTERED]", "token" => "[FILTERED]", "power" => "england" })
  end

  it "hides the typed sign-in code, the passkey credential, the address and the link's token (spec 042 AC-7.7)" do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
    filtered = filter.filter({ "sign_in_code" => "12345678", "credential" => { "id" => "x" }, "email" => "ann@example.org", "token" => "t", "name" => "Ann" })

    expect(filtered).to eq({ "sign_in_code" => "[FILTERED]", "credential" => "[FILTERED]", "email" => "[FILTERED]", "token" => "[FILTERED]", "name" => "Ann" })
  end

  it "hides the orders a seat sends (spec 022 AC-7.7)" do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
    filtered = filter.filter({ "orders" => { "lon" => "{}" }, "submit" => "1" })

    expect(filtered).to eq({ "orders" => "[FILTERED]", "submit" => "1" })
  end

  it "hides the unfinished order in a picker's query, and nothing else (spec 023 AC-3.7)" do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
    filtered = filter.filter({ "draft" => { "kind" => "move", "to" => "bel" }, "public_id" => "abc", "number" => "1" })

    expect(filtered).to eq({ "draft" => "[FILTERED]", "public_id" => "abc", "number" => "1" })
  end
end
