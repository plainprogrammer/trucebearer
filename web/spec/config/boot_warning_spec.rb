require "rails_helper"
require "open3"

# An operator runs rake tasks inside the production container, so a warning printed at boot appears in front of every one.
RSpec.describe "Booting in production" do
  it "prints no warning about the image_processing gem" do
    env = { "RAILS_ENV" => "production", "SECRET_KEY_BASE_DUMMY" => "1" }
    # Both streams: the production logger writes to stdout, so a warning it logs never reaches stderr.
    output, status = Open3.capture2e(env, RbConfig.ruby, "bin/rails", "runner", "puts :ok", chdir: Rails.root.to_s)

    expect(status).to be_success, output
    expect(output.lines(chomp: true)).to include("ok")
    expect(output).not_to include("image_processing")
  end
end
