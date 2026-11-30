require "rails_helper"
require "tempfile"

# Spec 051 D6, FR-2, AC-4.5: the disclaimer is read from web/NOTICE, and a damaged NOTICE fails here before it can drop the paragraph.
RSpec.describe NoticeText do
  it "returns the last paragraph of web/NOTICE with its line breaks joined" do
    last = File.read(Rails.root.join("NOTICE")).split(/\n{2,}/).map { |text| text.split.join(" ") }.reject(&:empty?).last

    expect(described_class.disclaimer).to eq(last)
    expect(last).to start_with("Trucebearer is an independent, unofficial companion")
    expect(last).not_to include("\n")
  end

  def with_notice(text)
    Tempfile.create("notice") do |file|
      file.write(text)
      file.flush
      yield file.path
    end
  end

  it "reads the last paragraph of any file shaped like it" do
    with_notice("Top\n\nTrucebearer is an independent, unofficial companion\nfor something.\n") do |path|
      expect(described_class.disclaimer(path)).to eq("Trucebearer is an independent, unofficial companion for something.")
    end
  end

  it "raises when the file does not end with the paragraph" do
    with_notice("Trucebearer is an independent, unofficial companion for x.\n\nSomething else last.\n") do |path|
      expect { described_class.disclaimer(path) }.to raise_error(/disclaimer paragraph/)
    end
  end

  it "raises when the file is missing" do
    expect { described_class.disclaimer("/nonexistent/NOTICE") }.to raise_error(/missing/)
  end
end
