require "spec_helper"

# Spec 046 D14: the adjustment count is written in one place, as the outcome tag is (spec 025 AC-8.2).
RSpec.describe "The adjustment count" do
  root = File.expand_path("../..", __dir__)

  it "is written only by the seat_orders/_adjust_count partial" do
    files = Dir.glob(File.join(root, "app/{views,helpers,models,controllers}/**/*")).select { |path| File.file?(path) }
    writers = files.select { |path| File.read(path).include?("adjust-count") }.map { |path| path.delete_prefix("#{root}/") }

    expect(writers).to eq([ "app/views/seat_orders/_adjust_count.html.erb" ])
  end
end
