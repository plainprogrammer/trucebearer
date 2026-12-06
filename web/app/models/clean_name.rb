# The one place a name a person types is cleaned: a game's, an account's and a passkey's label (docs/behavior/games-and-joining.md, "The game name";
# docs/behavior/access.md, "Accounts and signing in"). Control and format characters
# (which include the bidirectional ones and the invisible spaces) go, every run of whitespace becomes one space, and a result with
# nothing visible in it, or a value that is not text, is no name (nil). The limit of 40 characters is checked after cleaning, by the
# model that holds the name, and by a database check.
module CleanName
  LIMIT = 40 # characters, counted after cleaning
  CONTROLS = /[\p{Cc}\p{Cf}&&[^[:space:]\u200C\u200D]]/ # control and format characters, except whitespace and the two joiners
  SPACES = /[[:space:]\u115F\u1160\u3164\uFFA0\u2800]+/ # whitespace and the blank-looking fillers
  # A character that counts as visible: a letter, number, punctuation mark or symbol.
  VISIBLE = /[\p{L}\p{N}\p{P}\p{S}]/

  # Cleans a name a person typed (see the class comment for the steps).
  #
  # @param value [Object] what was typed; anything but a String is no name
  # @return [String, nil] the cleaned name, or nil for no name
  def self.call(value)
    return nil unless value.is_a?(String)

    cleaned = value.gsub(CONTROLS, "").gsub(SPACES, " ").strip
    cleaned.match?(VISIBLE) ? cleaned : nil
  end
end
