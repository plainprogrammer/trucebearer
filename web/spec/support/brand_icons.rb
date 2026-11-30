# Spec 052: what the brand icons are, shared by the head, the manifest and the byte specs.
module BrandIcons
  NAMES = %w[favicon.ico icon.svg icon.png icon-192.png icon-maskable-192.png icon-maskable-512.png apple-touch-icon.png].freeze
  # [rel, href, type, sizes] of the links, as the layout and the static pages write them (D5, D6).
  ICO_LINK = [ "icon", "/favicon.ico", nil, "16x16 32x32 48x48" ].freeze
  SVG_LINK = [ "icon", "/icon.svg", "image/svg+xml", nil ].freeze
  APPLE_LINK = [ "apple-touch-icon", "/apple-touch-icon.png", nil, nil ].freeze
  MANIFEST_LINK = [ "manifest", "/manifest.json", nil, nil ].freeze
  THEME = "#22262B".freeze

  def self.links(head) = head.css("link").map { |link| [ link["rel"], link["href"], link["type"], link["sizes"] ] }

  # "192x192" from a PNG's header: width and height are the two big-endian 32-bit numbers at bytes 16 to 23.
  def self.png_size(path)
    width, height = File.binread(path, 8, 16).unpack("N2")
    "#{width}x#{height}"
  end
end
