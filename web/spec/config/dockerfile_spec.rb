require "rails_helper"
require_relative "../support/deploy_config"

# Spec 051 D1, AC-2.4, AC-8.6: the image carries the two build arguments in its final stage, and NOTICE and LICENSE ship in it.
RSpec.describe "The Dockerfile and the image's contents" do
  let(:dockerfile) { File.read(Rails.root.join("Dockerfile")) }
  let(:stages) { dockerfile.split(/^(?=FROM )/).reject { |text| text.strip.empty? } }
  let(:final) { stages.last }

  it "declares both arguments with an empty default in the final stage only (AC-2.4)" do
    %w[TRUCEBEARER_VERSION TRUCEBEARER_COMMIT].each do |name|
      expect(final).to match(/^ARG #{name}=""$/)
      expect(stages[0...-1].join).not_to include(name)
    end
  end

  it "copies them to ENV in the KEY=value form, after the final stage's COPY of the app (AC-2.4)" do
    expect(final).to match(/^ENV TRUCEBEARER_VERSION=\$TRUCEBEARER_VERSION \\\n\s+TRUCEBEARER_COMMIT=\$TRUCEBEARER_COMMIT$/)
    expect(final.index("ENV TRUCEBEARER_VERSION")).to be > final.rindex("COPY ")
    expect(final).not_to match(/^ENV \w+ [^=\n]*$/) # the legacy "ENV KEY value" form fails the build check
  end

  it "does not exclude NOTICE or LICENSE from the build context (AC-2.4)" do
    patterns = File.readlines(Rails.root.join(".dockerignore"), chomp: true).reject { |line| line.empty? || line.start_with?("#", "!") }

    %w[NOTICE LICENSE].each do |name|
      excluded = patterns.select { |pattern| File.fnmatch?(pattern.delete_prefix("/").delete_suffix("/"), name, File::FNM_PATHNAME) }
      expect(excluded).to be_empty, "#{name} is excluded by #{excluded.inspect}"
    end
  end

  it "ships web/NOTICE with the additional term (AC-8.6)" do
    expect(File.read(Rails.root.join("NOTICE"))).to include("Additional term under AGPL section 7(c)")
    expect(Rails.root.join("LICENSE")).to exist
  end

  # Issue #54: Kamal builds its own image with this label, and checks it on every image it only pulls (kamal 2.12,
  # "is missing the 'service' label"). The image the Web image job publishes has to carry it too, equal to deploy.yml's service.
  it "labels the final stage with the service name deploy.yml uses, so Kamal accepts the published image" do
    service = DeployConfig.load("TRUCEBEARER_HOST" => "play.example.org").fetch("service")

    expect(final).to match(/^LABEL service="#{Regexp.escape(service)}"$/)
    expect(stages[0...-1].join).not_to match(/^LABEL service=/)
  end
end
