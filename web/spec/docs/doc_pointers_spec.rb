require "rails_helper"

# Code and tests point at the system documents instead of at the specs that were retired in #182: a comment or a test description
# gives the reason itself, or names a document and a heading of it, in one line, like this (the form this very spec checks):
#
#   (docs/behavior/access.md, "Seat claims")
#
# A pointer is only worth having if it still leads somewhere, so this spec checks every one: the document exists, and it has a
# heading with exactly that text. A mention of a behavior document that is not a complete pointer fails too, so a half-written
# pointer cannot slip through. Markdown files (README, the documents themselves, AGENTS.md) may link whole documents freely.
RSpec.describe "Pointers from code and tests to the system documents" do
  web = Rails.root
  docs = web.join("docs")
  behavior = docs.join("behavior")

  # The documents a pointer may name. design-system.md predates the behavior reference and is pointed at without a heading too.
  behavior_docs = %w[games-and-joining phase-lifecycle orders results-and-history access admin secrecy live-updates board about-and-self-hosting native-shells]

  scanned = %w[app lib config db spec bin].flat_map do |folder|
    Dir.glob(web.join(folder, "**", "*"))
  end.select { |path| File.file?(path) && path.match?(/\.(rb|erb|css|js|yml|rake|md)\z/) && !path.end_with?("spec/docs/doc_pointers_spec.rb") }
  scanned = scanned.reject { |path| path.end_with?(".md") } # a Markdown file may link a whole document

  mention = %r{docs/(?:behavior/)?([a-z][a-z-]*)\.md(, "([^"\n]+)")?}

  headings = lambda do |path|
    File.readlines(path, chomp: true).filter_map { |line| line[/\A\#{1,6} (.+)\z/, 1] }
  end

  def document_path(docs, name)
    [ docs.join("behavior", "#{name}.md"), docs.join("#{name}.md") ].find(&:exist?)
  end

  it "has every behavior document, each with a title" do
    behavior_docs.each do |name|
      path = behavior.join("#{name}.md")
      expect(path).to exist, "docs/behavior/#{name}.md is missing"
      expect(File.read(path)).to start_with("# ")
    end
    expect(docs.join("gem-boundary.md")).to exist
    expect(docs.join("README.md")).to exist
  end

  it "has no two headings alike in one document, so a heading names one place" do
    (behavior_docs.map { |name| behavior.join("#{name}.md") } + [ docs.join("gem-boundary.md") ]).select(&:exist?).each do |path|
      found = headings.call(path)
      expect(found.tally.select { |_, count| count > 1 }.keys).to be_empty, "#{path.basename} repeats a heading"
    end
  end

  it "points at a document and a heading that exist, in one line, in every comment and description that names a behavior document" do
    problems = []
    scanned.each do |path|
      File.foreach(path).with_index(1) do |line, number|
        line.scan(mention) do |name, quoted, heading|
          next unless behavior_docs.include?(name) || name == "gem-boundary" || (name == "design-system" && quoted)

          where = "#{Pathname(path).relative_path_from(web)}:#{number}"
          file = document_path(docs, name)
          if file.nil?
            problems << "#{where} names docs/#{name}.md, which does not exist"
          elsif quoted.nil?
            problems << "#{where} names #{name}.md without a heading in quotes" unless name == "design-system"
          elsif !headings.call(file).include?(heading)
            problems << "#{where} names the heading #{heading.inspect}, which #{name}.md does not have"
          elsif heading.include?("`")
            problems << "#{where} names a heading with a backtick; pointers use headings without them"
          end
        end
      end
    end
    expect(problems).to be_empty, problems.join("\n")
  end

  it "finds pointers to check, so a change of form cannot make the check pass with nothing to look at" do
    pointers = scanned.sum do |path|
      File.foreach(path).sum { |line| line.scan(mention).count { |name, quoted, _| behavior_docs.include?(name) && quoted } }
    end
    expect(pointers).to be > 10
  end

  it "has cross-references between the behavior documents that name a document and a heading that exist" do
    problems = []
    (behavior_docs.map { |name| behavior.join("#{name}.md") }).each do |path|
      File.read(path).scan(/`([a-z-]+\.md)`, "([^"\n]+)"/) do |file, heading|
        target = [ behavior.join(file), docs.join(file) ].find(&:exist?)
        if target.nil?
          problems << "#{path.basename} names #{file}, which does not exist"
        elsif !headings.call(target).include?(heading)
          problems << "#{path.basename} names the heading #{heading.inspect}, which #{file} does not have"
        end
      end
    end
    expect(problems).to be_empty, problems.join("\n")
  end

  it "knows only the documents it lists, so a pointer to a misspelled document fails" do
    unknown = []
    scanned.each do |path|
      File.foreach(path).with_index(1) do |line, number|
        line.scan(%r{docs/behavior/([a-z][a-z-]*)\.md}) do |(name)|
          unknown << "#{Pathname(path).relative_path_from(web)}:#{number} names docs/behavior/#{name}.md" unless behavior_docs.include?(name)
        end
      end
    end
    expect(unknown).to be_empty, unknown.join("\n")
  end
end
