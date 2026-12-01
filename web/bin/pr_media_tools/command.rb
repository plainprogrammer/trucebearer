require "fileutils"
require_relative "error"
require_relative "publisher"

module PrMediaTools
  # What bin/pr-media does, in order: clear the media of earlier runs, run the media-tagged specs with capture on, and (given a pull
  # request number) publish the result. --no-run skips the first two so files can be published again; --dry-run changes nothing.
  class Command
    FRAMES = ".frames" # where the capture helper (spec/support/media.rb) keeps frames until a clip is built
    SPECS = %w[ bundle exec rspec --tag media ].freeze

    # runner takes the web/ folder and the spec files to run ([] for all media specs), and raises PrMediaTools::Error when they fail.
    def initialize(root:, out:, publisher:, runner: method(:run_specs))
      @root = root
      @out = out
      @publisher = publisher
      @runner = runner
    end

    def run(number: nil, dry_run: false, capture: true, only: [])
      capture_media(dry_run, only) if capture

      if number
        @publisher.publish(number, dry_run: dry_run)
      else
        list
      end
    end

    private

    def capture_media(dry_run, only)
      if dry_run
        @out.puts "Dry run: would clear #{Publisher::MEDIA}, then run: MEDIA=1 #{[ *SPECS, *only ].join(' ')}\n\n"
      else
        clear
        @runner.call(@root, only)
      end
    end

    # Only what capture makes: finished PNG, GIF and MP4 files and the frames folder.
    def clear
      dir = File.join(@root, Publisher::MEDIA)
      return unless File.directory?(dir)

      FileUtils.rm_rf(File.join(dir, FRAMES))
      Dir.children(dir).each do |name|
        FileUtils.rm_f(File.join(dir, name)) if Publisher::EXTENSIONS.include?(File.extname(name).downcase)
      end
    end

    def list
      names = @publisher.files
      if names.empty?
        @out.puts "Nothing was captured in #{Publisher::MEDIA}."
      else
        @out.puts "Captured in #{Publisher::MEDIA}:\n#{names.map { |name| "  #{name}" }.join("\n")}\n\n" \
                  "Publish with: bin/pr-media --no-run <pull request number>"
      end
    end

    def run_specs(root, only)
      raise Error, "The media specs failed." unless system({ "MEDIA" => "1" }, *SPECS, *only, chdir: root)
    end
  end
end
