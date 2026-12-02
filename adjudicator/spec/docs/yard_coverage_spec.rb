# frozen_string_literal: true

require "open3"
require "tmpdir"
require "yard"

# The public interface carries YARD tags next to the code (docs/interface.md keeps the
# behavior; the tags keep the types, the raises and the pointers back to it). Internal
# classes are tagged `@private` and stay out of the output. YARD runs in process on the
# source, never saving a registry, so nothing is written into the repository.
RSpec.describe "the YARD documentation of the public interface" do
  let(:gem_root) { File.expand_path("../..", __dir__) }
  let(:interface_page) { File.read(File.join(gem_root, "docs", "interface.md")) }

  before(:context) do
    root = File.expand_path("../..", __dir__)
    YARD::Registry.clear
    YARD::Logger.instance.enter_level(YARD::Logger::FATAL) do
      YARD.parse(Dir[File.join(root, "lib", "**", "*.rb")])
    end
  end

  def hidden?(object)
    object.has_tag?(:private) || (object.namespace.root? ? false : hidden?(object.namespace))
  end

  def public_objects
    YARD::Registry.all(:class, :module, :method, :constant).select do |object|
      object.visibility == :public && !hidden?(object)
    end
  end

  def parameter_names(method)
    method.parameters.map { |name, _default| name.to_s.delete_prefix("**").delete_prefix("*").delete_prefix("&").delete_suffix(":") }
  end

  it "leaves no public class, module, method or constant undocumented" do
    undocumented = public_objects.select { |object| object.docstring.blank? }
    expect(undocumented.map(&:path)).to be_empty
  end

  it "gives every public method a @return, except initialize" do
    missing = public_objects.select { |object| object.is_a?(YARD::CodeObjects::MethodObject) && object.name != :initialize }
                            .reject { |method| method.has_tag?(:return) }
    expect(missing.map(&:path)).to be_empty
  end

  it "gives every parameter of every public method a @param" do
    missing = public_objects.select { |object| object.is_a?(YARD::CodeObjects::MethodObject) }.flat_map do |method|
      documented = method.tags(:param).map(&:name)
      (parameter_names(method) - documented).map { |name| "#{method.path}(#{name})" }
    end
    expect(missing).to be_empty
  end

  it "documents every class, module and method that docs/interface.md names in a heading" do
    named = interface_page.lines.grep(/\A#+ /).flat_map { |heading| heading.scan(/`([^`]+)`/).flatten }
                          .filter_map { |token| token[/\A(?:TA::\w+(?:::\w+)*[.#]?\w*[?]?|TA\.\w+|Map#\w+[?]?)/] }
                          .map { |token| token.sub(/\ATA\./, "Trucebearer::Adjudicator.").sub(/\ATA::/, "Trucebearer::Adjudicator::").sub(/\AMap#/, "Trucebearer::Adjudicator::Map#") }
                          .map { |token| token.delete_suffix(".").delete_suffix("#") }
                          .uniq
    expect(named).not_to be_empty

    unknown = named.reject { |path| YARD::Registry.at(path) && !hidden?(YARD::Registry.at(path)) && !YARD::Registry.at(path).docstring.blank? }
    expect(unknown).to be_empty
  end

  it "builds with yard doc and no warning" do
    Dir.mktmpdir do |output|
      log, status = Open3.capture2e("bundle", "exec", "yard", "doc", "--no-save", "--no-cache", "-o", output, chdir: gem_root)
      expect(status).to be_success
      expect(log.lines.grep(/\[(warn|error)\]/)).to be_empty
    end
  end
end
