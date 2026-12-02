require "rails_helper"

# Specs and plans are working documents while a feature is built, and the pull request that ships it folds their lasting rules into
# docs/behavior/ and deletes them (web/AGENTS.md, "Documents and specs"). So nothing outside a spec folder may cite one: no spec
# number, no decision (D3), requirement (FR-2) or criterion (AC-1.2) of a retired spec, and no path into one. A spec folder in
# progress is outside the scan, so a feature branch with its own spec passes. This file is skipped by name, and builds the one
# path pattern from fragments, because it has to write the forms it forbids.
RSpec.describe "No reference to a retired spec" do
  web = Rails.root
  text_files = %w[rb erb css js yml yaml md rake txt json ru html].freeze
  skipped = %w[log tmp node_modules storage vendor public/assets .git coverage].freeze
  spec_folder = File.join("docs", "spec" + "s")

  files = Dir.glob(web.join("**", "*"), File::FNM_DOTMATCH).select do |path|
    next false unless File.file?(path)

    relative = Pathname(path).relative_path_from(web).to_s
    text_files.include?(File.extname(path).delete(".")) &&
      skipped.none? { |dir| relative == dir || relative.start_with?("#{dir}/") } &&
      !relative.start_with?("#{spec_folder}/") && !relative.end_with?("spec/docs/retired_specs_spec.rb")
  end

  spec_number = /\b[sS]pec[s]? [0-9]{3}\b/
  criterion = /\b(?:D[0-9]{1,2}|N?FR-[0-9]+|AC-[0-9]+(?:\.[0-9]+)?[a-z]?)\b/
  folder = %r{docs/spec#{"s"}/}

  scan = lambda do |pattern|
    files.flat_map do |path|
      relative = Pathname(path).relative_path_from(web).to_s
      File.foreach(path).with_index(1).filter_map do |line, number|
        next unless line.match?(pattern)
        "#{relative}:#{number}: #{line.strip[0, 120]}"
      end
    end
  end

  it "scans the files it should, so a change of the folder rules cannot make it pass on nothing" do
    relatives = files.map { |path| Pathname(path).relative_path_from(web).to_s }
    expect(relatives).to include("app/models/instance_info.rb", "config/routes.rb", "docs/design-system.md", "README.md")
  end

  it "has no spec number in code, tests, configuration or documents" do
    expect(scan.call(spec_number)).to be_empty
  end

  it "has no decision, requirement or criterion number of a retired spec" do
    expect(scan.call(criterion)).to be_empty
  end

  it "has no path into a spec folder" do
    expect(scan.call(folder)).to be_empty
  end

  it "has no behavior document section still waiting to be written" do
    waiting = Dir.glob(web.join("docs", "**", "*.md")).reject { |path| path.include?("/#{spec_folder}/") }
                 .select { |path| File.read(path).include?("Not yet " + "written") }
    expect(waiting).to be_empty
  end
end
