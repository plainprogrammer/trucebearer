require_relative "../../bin/release_tools/version"

# Issue #54: the app's version lives in the git tag web-vX.Y.Z. Inside the tree, the newest "## X.Y.Z (date)" heading of
# CHANGELOG.md is the record of the last release, so that is what the release script reads.
RSpec.describe ReleaseTools::Version do
  describe ".read" do
    let(:changelog) do
      <<~MD
        # Changelog

        ## Unreleased

        - Something new.

        ## 0.2.1 (2026-12-05)

        - A fix.

        ## 0.2.0 (2026-12-01)

        - A feature.
      MD
    end

    it "returns the newest released version, the first heading in file order" do
      expect(described_class.read(changelog)).to eq("0.2.1")
    end

    it "does not take Unreleased for a version" do
      expect(described_class.read("## Unreleased\n\n- Something.\n")).to be_nil
    end

    it "is nil before the first release" do
      expect(described_class.read("# Changelog\n\nIntro.\n\n## Unreleased\n")).to be_nil
    end

    it "ignores text that only looks like a heading" do
      text = "Release notes: ## 9.9.9 (soon)\n    ## 8.8.8 (indented)\n### 7.7.7 (a subsection)\n## 6.6 (two numbers)\n## 5.5.5-rc.1 (prerelease)\n"

      expect(described_class.read(text)).to be_nil
    end
  end

  describe ".resolve" do
    it "bumps the patch number" do
      expect(described_class.resolve("patch", "0.1.2")).to eq("0.1.3")
    end

    it "bumps the minor number and resets patch" do
      expect(described_class.resolve("minor", "0.1.2")).to eq("0.2.0")
    end

    it "bumps the major number and resets minor and patch" do
      expect(described_class.resolve("major", "0.1.2")).to eq("1.0.0")
    end

    it "accepts an explicit version that is higher than the current one" do
      expect(described_class.resolve("0.3.0", "0.1.2")).to eq("0.3.0")
    end

    it "compares numbers, not strings" do
      expect(described_class.resolve("0.10.0", "0.9.0")).to eq("0.10.0")
    end

    it "refuses an explicit version equal to or lower than the current one" do
      expect { described_class.resolve("0.1.2", "0.1.2") }.to raise_error(ReleaseTools::Error, /higher/)
      expect { described_class.resolve("0.0.9", "0.1.2") }.to raise_error(ReleaseTools::Error, /higher/)
    end

    it "refuses anything that is not plain X.Y.Z, prereleases included" do
      [ "1.0", "v1.0.0", "1.0.0-rc.1", "0.01.0", "00.1.0", "banana", "" ].each do |bad|
        expect { described_class.resolve(bad, "0.1.2") }.to raise_error(ReleaseTools::Error, /X\.Y\.Z/)
      end
    end

    it "refuses to bump from a current version that is not X.Y.Z" do
      expect { described_class.resolve("patch", "1.0") }.to raise_error(ReleaseTools::Error, /current version/)
    end

    context "before the first release, with no current version" do
      it "accepts an explicit X.Y.Z, whatever it is" do
        expect(described_class.resolve("0.1.0", nil)).to eq("0.1.0")
        expect(described_class.resolve("0.0.0", nil)).to eq("0.0.0")
      end

      it "refuses major, minor and patch, because there is nothing to bump" do
        %w[major minor patch].each do |word|
          expect { described_class.resolve(word, nil) }.to raise_error(ReleaseTools::Error, /first release.*X\.Y\.Z/i)
        end
      end

      it "still refuses what is not X.Y.Z" do
        expect { described_class.resolve("1.0", nil) }.to raise_error(ReleaseTools::Error, /X\.Y\.Z/)
      end
    end
  end
end
