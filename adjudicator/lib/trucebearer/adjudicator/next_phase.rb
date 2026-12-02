# frozen_string_literal: true

module Trucebearer
  module Adjudicator
    # What the step between two phases gives (docs/interface.md, "The next phase"): the position to play
    # next, the power that has won alone (or nil), and the phase the step skipped (:adjustment or nil).
    # Storable: its hash form carries format.
    NextPhase = Data.define(:position, :winner, :skipped) do
      include Shape::Marshalable

      # Builds what the step between two phases gives.
      #
      # @param position [Position] the position to play next (the final position when a power has won)
      # @param winner [Symbol, nil] the power that has won alone, or nil
      # @param skipped [Symbol, nil] +:adjustment+ when that phase was skipped, or nil
      # @raise [InvalidInput] when a field has the wrong type or the combination is impossible (docs/interface.md, "The next phase")
      def initialize(position:, winner:, skipped:)
        Shape.instance_of!(position, Position, "position")
        Shape.symbol_of(winner, Shape::POWERS, "winner", "power") unless winner.nil?
        unless skipped.nil? || skipped == :adjustment
          raise InvalidInput, "\"skipped\" must be :adjustment or nil, got #{skipped.inspect}"
        end
        check!(position, winner, skipped)
        super(position: position, winner: winner, skipped: skipped)
      end

      # Converts the object to its hash form, which can be written as JSON (docs/interface.md, "Value objects").
      #
      # @return [Hash{String => Object}] the hash form; it carries a +"format"+ key
      def to_h
        { "format" => Shape::FORMAT, "position" => position.to_h, "winner" => winner&.to_s, "skipped" => skipped&.to_s }
      end

      # Rebuilds a NextPhase from its hash form, the shape +JSON.parse+ returns (docs/interface.md, "Value objects").
      #
      # @param hash [Hash] exactly the hash form +to_h+ gives, with string keys and string identifiers
      # @return [NextPhase]
      # @raise [InvalidInput] when the hash is malformed, has a missing or unknown key or +format+, or describes an impossible object
      def self.from_h(hash)
        Shape.format!(hash)
        Shape.keys!(hash, %w[format position winner skipped])
        new(position: Position.from_h(hash["position"]),
            winner: hash["winner"].nil? ? nil : Shape.text_of(hash["winner"], Shape::POWERS, "winner", "power"),
            skipped: hash["skipped"].nil? ? nil : Shape.text_of(hash["skipped"], [:adjustment], "skipped", "phase"))
      end

      private

      # The impossible objects: a winner with a skipped phase; a winner whose position is not the final
      # position of a won game (a fall retreat position, nothing dislodged, no standoff, and the winner
      # owns at least the map's victory_centers); a skipped adjustment whose position is not the spring
      # movement position.
      def check!(position, winner, skipped)
        raise InvalidInput, "a winner and a skipped phase cannot go together" if winner && skipped

        if winner
          final = position.season == :fall && position.phase == :retreat && position.dislodged_units.empty? && position.standoffs.empty?
          raise InvalidInput, "a winner needs the final position: a fall retreat position with nothing dislodged and no standoff" unless final

          owned = position.ownership.count { |_, owner| owner == winner }
          if owned < Map.classic.victory_centers
            raise InvalidInput, "#{winner.inspect} owns #{owned} supply centers, fewer than the #{Map.classic.victory_centers} that win"
          end
        end
        return unless skipped && !(position.season == :spring && position.phase == :movement)

        raise InvalidInput, "a skipped adjustment phase leads to a spring movement position, got #{position.season.inspect} #{position.phase.inspect}"
      end
    end
  end
end
