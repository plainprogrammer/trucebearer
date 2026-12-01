require_relative "error"

module ReleaseTools
  # The app's version lives in the git tag web-vX.Y.Z. Inside the tree, the newest "## X.Y.Z (date)" heading of CHANGELOG.md is the
  # record of the last release, so that is what this reads and what a bump starts from. There is no version file.
  module Version
    NUMBER = /(?:0|[1-9]\d*)/
    STRICT = /\A#{NUMBER}(?:\.#{NUMBER}){2}\z/
    HEADING = /^## (#{NUMBER}(?:\.#{NUMBER}){2}) \(/
    BUMPS = %w[ major minor patch ].freeze

    module_function

    # The newest released version in the CHANGELOG text (the first heading in file order), or nil before the first release.
    def read(changelog_text)
      changelog_text[HEADING, 1]
    end

    # `arg` is major, minor, patch, or an explicit X.Y.Z higher than `current`. Before the first release (`current` is nil) only an
    # explicit X.Y.Z is accepted, because there is nothing to bump. Prereleases are not made here.
    def resolve(arg, current)
      if current.nil?
        raise Error, "This is the first release, so give the version as X.Y.Z (for example 0.1.0), not #{arg.inspect}." if BUMPS.include?(arg)

        return explicit(arg)
      end

      raise Error, "The current version #{current.inspect} is not X.Y.Z." unless STRICT.match?(current)
      return bump(arg, current) if BUMPS.include?(arg)

      explicit(arg)
      raise Error, "Version #{arg} must be higher than the current version #{current}." unless (parts(arg) <=> parts(current)) == 1

      arg
    end

    def explicit(arg)
      raise Error, "Give major, minor, patch or a version like X.Y.Z (got #{arg.inspect})." unless STRICT.match?(arg)

      arg
    end

    def bump(kind, current)
      major, minor, patch = parts(current)
      case kind
      when "major" then "#{major + 1}.0.0"
      when "minor" then "#{major}.#{minor + 1}.0"
      else "#{major}.#{minor}.#{patch + 1}"
      end
    end

    def parts(version)
      version.split(".").map(&:to_i)
    end
  end
end
