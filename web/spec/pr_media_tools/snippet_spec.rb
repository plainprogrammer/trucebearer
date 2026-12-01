require_relative "../../bin/pr_media_tools/snippet"

RSpec.describe PrMediaTools::Snippet do
  let(:base) { "https://example.test/org/repo/raw/pr-media" }

  def build(number, *names) = described_class.build(number, names, base_url: base)

  it "embeds PNGs and GIFs as images and links MP4s, each with alt text taken from the file name" do
    text = build(162, "create-and-join.mp4", "create-and-join.gif", "new-game.png")

    expect(text).to eq(<<~MD.chomp)
      ![create and join](https://example.test/org/repo/raw/pr-media/162/create-and-join.gif)

      [create and join (MP4)](https://example.test/org/repo/raw/pr-media/162/create-and-join.mp4)

      ![new game](https://example.test/org/repo/raw/pr-media/162/new-game.png)
    MD
  end

  it "turns underscores into spaces in the alt text" do
    expect(build(7, "host_link.png")).to start_with("![host link](")
  end

  it "ignores files that are not PNG, GIF or MP4" do
    expect(build(7, "notes.txt", "a.png")).to eq("![a](#{base}/7/a.png)")
  end

  it "is empty when there is nothing to show" do
    expect(build(7)).to eq("")
  end
end
