# frozen_string_literal: true

# The build-history documents (specs and plans) are retired: the gem's documents describe
# the system as it is now, and nothing may point back at the history. The patterns are
# assembled from pieces so that this file doesn't match itself.
RSpec.describe "the retired build-history documents" do
  let(:gem_root) { File.expand_path("../..", __dir__) }
  let(:this_file) { File.expand_path(__FILE__) }

  let(:patterns) do
    {
      "a numbered spec" => Regexp.new("spec" + " \\d{3}", Regexp::IGNORECASE),
      "a path into the retired folder" => Regexp.new("docs/" + "specs"),
      "an acceptance-criterion number" => Regexp.new("\\bA" + "C-\\d"),
      "a functional-requirement number" => Regexp.new("\\bF" + "R-\\d"),
      "a story number" => Regexp.new("\\bSto" + "ry \\d"),
      "a gate" => Regexp.new("\\bGa" + "te [AB]\\b"),
      "a decision number" => Regexp.new("\\bD\\d+\\b")
    }
  end

  # Everything the gem's own folder holds, except the DATC reference copy (never edited), the
  # installed gems, the YARD output, git's own files, and the spec and plan of a feature that is
  # still being built (they are working documents that the shipping pull request folds into the
  # documents and deletes).
  let(:files) do
    Dir.glob("**/*", File::FNM_DOTMATCH, base: gem_root)
       .reject { |path| path.match?(%r{\A(\.git/|docs/reference/|vendor/|doc/|\.yardoc/|\.bundle/|tmp/|docs/#{"spec" + "s"}/)}) }
       .map { |path| File.join(gem_root, path) }
       .select { |path| File.file?(path) && path != this_file && File.extname(path) != ".gem" }
       .reject { |path| File.basename(path) == "Gemfile.lock" }
  end

  it "is not cited anywhere in the gem" do
    found = files.flat_map do |path|
      File.readlines(path, chomp: true).each_with_index.flat_map do |line, index|
        patterns.filter_map do |name, pattern|
          "#{path.delete_prefix("#{gem_root}/")}:#{index + 1}: #{name}" if line.match?(pattern)
        end
      end
    end
    expect(found).to be_empty
  end
end
