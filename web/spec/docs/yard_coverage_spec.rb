require "rails_helper"
require "open3"
require "tmpdir"
require "yard"

# The app's API reference is built with YARD from the files listed in .yardopts: the rules engine (the app's whole contact with the
# gem), the models and the concerns that carry the access rules. Only those are documented this way, and no controller or view is.
# YARD is a development tool: nothing is written into the repository (doc/ and .yardoc/ are ignored), and the docs build with no
# warnings. Types never name a gem class (docs/gem-boundary.md, "The rules engine"): the boundary spec would fail on one.
RSpec.describe "The YARD reference of the app" do
  root = Rails.root
  tagged = File.readlines(root.join(".yardopts"), chomp: true).select { |line| line.start_with?("app/") }

  before(:context) do
    YARD::Registry.clear
    YARD::Logger.instance.enter_level(YARD::Logger::FATAL) do
      YARD.parse(tagged.map { |path| Rails.root.join(path).to_s })
    end
  end

  def public_objects
    YARD::Registry.all(:class, :module, :method, :constant).select { |object| object.visibility == :public && !object.has_tag?(:private) }
  end

  it "lists the files it documents, and each exists" do
    expect(tagged).to include("app/models/rules_engine.rb", "app/controllers/concerns/resumable_games.rb", "app/controllers/concerns/game_access.rb")
    expect(tagged.reject { |path| root.join(path).exist? }).to be_empty
  end

  it "leaves no public class, module, method or constant of those files undocumented" do
    expect(public_objects.select { |object| object.docstring.blank? }.map(&:path)).to be_empty
  end

  it "gives every public method of the rules engine a return, and a param for each parameter it takes" do
    methods = YARD::Registry.all(:method).select { |m| m.path.start_with?("RulesEngine") && m.visibility == :public && !m.has_tag?(:private) }
    expect(methods).not_to be_empty
    missing = methods.flat_map do |method|
      names = method.parameters.map { |name, _| name.to_s.delete_prefix("**").delete_prefix("*").delete_prefix("&").delete_suffix(":") }
      problems = []
      problems << "#{method.path} has no @return" unless method.has_tag?(:return) || method.name == :initialize
      names.each { |name| problems << "#{method.path} has no @param #{name}" unless method.tags(:param).any? { |tag| tag.name == name } }
      problems
    end
    expect(missing).to be_empty, missing.join("\n")
  end

  it "builds the HTML with yard doc and no warnings (links are only checked when the output is written)" do
    Dir.mktmpdir do |directory|
      output, status = Open3.capture2e("bundle", "exec", "yard", "doc", "--no-save", "--no-stats", "--output-dir", directory, chdir: root.to_s)
      expect(status).to be_success, output
      expect(output).not_to match(/\[warn\]|\[error\]/), output
      expect(File.exist?(File.join(directory, "index.html"))).to be(true)
    end
  end

  it "names no gem class in a tag" do
    tags = YARD::Registry.all.flat_map { |object| object.tags.flat_map { |tag| Array(tag.types) } }
    expect(tags.grep(/Trucebearer|Adjudicator|\bTA\b/)).to be_empty
  end
end
