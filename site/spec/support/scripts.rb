require "json"

# Reads the published scripts as text. The data files are comments and one
# JSON value, so no JavaScript engine is needed.
module Scripts
  def self.data(site, name)
    json = site.read("assets/data/#{name}.js").sub(%r{\A(//.*\n)+}, "")
    JSON.parse(json[/\Awindow\.\w+ = (.*);\s*\z/m, 1])
  end
end
