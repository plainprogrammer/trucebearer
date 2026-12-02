# frozen_string_literal: true

require "rubygems"
require "rubygems/package"
require "tmpdir"

# The release script and the DATC report script are development tooling, and the
# gem is published to RubyGems from 0.3.1 on. These examples pin what ships and
# the metadata RubyGems shows.
RSpec.describe "the packaged gem" do
  let(:gem_root) { File.expand_path("../..", __dir__) }
  let(:gemspec) { Gem::Specification.load(File.join(gem_root, "trucebearer-adjudicator.gemspec")) }
  let(:repository) { "https://github.com/plainprogrammer/trucebearer" }

  it "holds nothing from bin/" do
    expect(gemspec.files.grep(%r{\Abin/})).to be_empty
  end

  it "holds no release tooling" do
    expect(gemspec.files.grep(/release_tools/)).to be_empty
  end

  it "holds neither the DATC report nor its script" do
    expect(gemspec.files.grep(/datc_report|datc-compliance/)).to be_empty
  end

  describe "the file list" do
    let(:top_level) { %w[CHANGELOG.md LICENSE README.md] }

    it "is lib/, data/ and three top-level files, and nothing else" do
      stray = gemspec.files.reject { |path| path.start_with?("lib/", "data/") || top_level.include?(path) }
      expect(stray).to be_empty
    end

    it "holds the three top-level files, the entry point and the classic map" do
      expect(gemspec.files).to include(*top_level, "lib/trucebearer/adjudicator.rb", "data/maps/classic.yml")
    end

    it "holds no spec, doc or reference copy" do
      expect(gemspec.files.grep(%r{\A(spec|docs)/|datc-v3\.4})).to be_empty
    end

    it "holds no YARD configuration or output" do
      expect(gemspec.files.grep(%r{\A(\.yardopts|\.yardoc/|doc/)})).to be_empty
    end

    it "gives YARD no place in the gemspec, so the gem has no dependencies at all" do
      expect(gemspec.dependencies).to be_empty
    end
  end

  describe "the Ruby requirement" do
    it "is the root .ruby-version, evaluated when the gemspec loads" do
      pinned = File.read(File.expand_path("../.ruby-version", gem_root)).strip
      expect(gemspec.required_ruby_version).to eq(Gem::Requirement.new(">= #{pinned}"))
    end
  end

  describe "the metadata RubyGems shows" do
    it "allows pushing to rubygems.org only" do
      expect(gemspec.metadata["allowed_push_host"]).to eq("https://rubygems.org")
    end

    it "requires multi-factor sign-in to push" do
      expect(gemspec.metadata["rubygems_mfa_required"]).to eq("true")
    end

    it "points the homepage at the repository" do
      expect(gemspec.homepage).to eq(repository)
    end

    %w[source_code_uri changelog_uri bug_tracker_uri documentation_uri].each do |key|
      it "gives #{key} under the repository" do
        expect(gemspec.metadata[key]).to start_with("#{repository}/")
      end
    end

    it "sends bug reports to the repository's Issues" do
      expect(gemspec.metadata["bug_tracker_uri"]).to eq("#{repository}/issues")
    end

    it "points the documentation at this release's interface page" do
      expect(gemspec.metadata["documentation_uri"])
        .to eq("#{repository}/blob/adjudicator-v#{gemspec.version}/adjudicator/docs/interface.md")
    end
  end

  describe "the built .gem" do
    # Builds into a temporary folder from the gem's own folder, the way a
    # maintainer's `gem build` runs, and reads the result back.
    let(:built) do
      Dir.mktmpdir do |dir|
        path = File.join(dir, "built.gem")
        Gem::DefaultUserInteraction.use_ui(Gem::SilentUI.new) do
          Dir.chdir(gem_root) { Gem::Package.build(gemspec.dup, false, false, path) }
        end
        package = Gem::Package.new(path)
        { spec: package.spec, files: package.contents }
      end
    end

    it "holds the same files as the gemspec lists" do
      expect(built[:files]).to match_array(gemspec.files)
    end

    it "carries the evaluated Ruby requirement, not the code that read it" do
      pinned = File.read(File.expand_path("../.ruby-version", gem_root)).strip
      expect(built[:spec].required_ruby_version).to eq(Gem::Requirement.new(">= #{pinned}"))
    end

    it "carries the push host and the multi-factor setting" do
      expect(built[:spec].metadata).to include("allowed_push_host" => "https://rubygems.org",
                                               "rubygems_mfa_required" => "true")
    end
  end
end
