# The six-character code (docs/behavior/games-and-joining.md, "The join code"). 22 characters with no look-alikes: none of 0 O Q 1 I L 2 Z 5 S 8 B U V.
module JoinCode
  # The 22 characters a join code is made of: none that look alike on a phone screen.
  ALPHABET = %w[A C D E F G H J K M N P R T W X Y 3 4 6 7 9].freeze
  # How many characters a join code has.
  LENGTH = 6
  # The shape of a whole, normalised code.
  SHAPE = /\A[#{ALPHABET.join}]{#{LENGTH}}\z/

  # Makes a new random code with the secure random generator and nothing else.
  #
  # @return [String] six characters from the alphabet
  def self.generate = Array.new(LENGTH) { ALPHABET[SecureRandom.random_number(ALPHABET.size)] }.join

  # Upper-cased (ASCII letters only), spaces and hyphens removed. Nothing is converted into another character.
  # Returns nil for anything that is not a code.
  def self.normalize(input)
    code = input.to_s.upcase(:ascii).delete(" \t-")
    code if code.match?(SHAPE)
  end

  # A code split in two groups of three, as it is shown.
  #
  # @param code [String] a normalised code
  # @return [Array<String>] two groups of three characters
  def self.groups(code) = [ code[0, 3], code[3, 3] ]
end
