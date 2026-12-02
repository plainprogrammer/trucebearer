# frozen_string_literal: true

require "yaml"

module Trucebearer
  module Adjudicator
    # The map: provinces, powers and what touches what. Query-only, never stored.
    # Built once from data/maps/classic.yml when this file is required.
    class Map
      # One of the seven powers. A query result, not a value object: it has no hash form.
      # Fields: +id+ (a Symbol such as +:england+) and +name+ (a String such as +"England"+).
      Power = Data.define(:id, :name)

      # One province of the map. A query result, not a value object: it has no hash form.
      # Fields: +id+ (Symbol), +name+ (String), +type+ (+:inland+, +:coastal+ or +:sea+),
      # +coasts+ (Array of Symbol, empty unless the coast is split), +supply_center+ (Boolean)
      # and +home+ (the power whose home center it is, or nil).
      Province = Data.define(:id, :name, :type, :coasts, :supply_center, :home)

      # The data file the map is built from (docs/map-format.md).
      # @private
      DATA_PATH = File.expand_path("../../../data/maps/classic.yml", __dir__)

      # The neighbors of a location that has none.
      # @private
      NO_NEIGHBORS = Set.new.freeze

      class << self
        # The classic map. Takes no path: the gem has one map, built in. The loader
        # and the constructor are private, so there is no way to load another file
        # (docs/interface.md, "Map"; docs/map-format.md).
        #
        # @return [Map] the same object on every call
        attr_reader :classic

        private

        def from_file(path)
          # freeze: true makes every string in the map immutable, names included.
          raw = YAML.safe_load_file(path, permitted_classes: [], aliases: false, freeze: true)
          starting_units = raw["starting_units"].map do |u|
            { power: u["power"].to_sym, type: u["type"].to_sym,
              province: u["province"].to_sym, coast: u["coast"]&.to_sym }.freeze
          end.sort_by { |u| u[:province] }.freeze
          new(
            id: raw["map"],
            powers: raw["powers"].map { |p| Power.new(id: p["id"].to_sym, name: p["name"]) },
            provinces: raw["provinces"].map { |p| build_province(p) },
            armies: raw["armies"].to_h { |from, tos| [from.to_sym, tos.map(&:to_sym).to_set.freeze] }.freeze,
            fleets: raw["fleets"].to_h { |from, tos| [fleet_key(from), tos.map { |to| fleet_key(to) }.to_set.freeze] }.freeze,
            starting_units: starting_units,
            victory_centers: raw["victory_centers"]
          )
        end

        def build_province(entry)
          Province.new(
            id: entry["id"].to_sym,
            name: entry["name"],
            type: entry["type"].to_sym,
            coasts: entry.fetch("coasts", []).map(&:to_sym).freeze,
            supply_center: entry.fetch("supply_center", false),
            home: entry["home"]&.to_sym
          )
        end

        # "spa/nc" -> [:spa, :nc]; "alb" -> [:alb, nil]
        def fleet_key(text)
          province, coast = text.split("/")
          [province.to_sym, coast&.to_sym].freeze
        end
      end

      private_class_method :new

      # @return [String] the map identifier, +"classic"+
      attr_reader :id

      # @return [Array<Power>] the seven powers, sorted by identifier
      attr_reader :powers

      # @return [Array<Province>] the 75 provinces, sorted by identifier
      attr_reader :provinces

      # @return [Array<Symbol>] the identifiers of the 34 supply-center provinces, sorted
      attr_reader :supply_centers

      # The number of supply centers that win the game alone: more than half of them
      # (docs/interface.md, "Map#victory_centers").
      #
      # @return [Integer] 18 for the classic map
      attr_reader :victory_centers

      # @private
      def initialize(id:, powers:, provinces:, armies:, fleets:, starting_units:, victory_centers:)
        @id = id.freeze
        @powers = powers.sort_by(&:id).freeze
        @provinces = provinces.sort_by(&:id).freeze
        @powers_by_id = @powers.to_h { |power| [power.id, power] }.freeze
        @provinces_by_id = @provinces.to_h { |province| [province.id, province] }.freeze
        @supply_centers = @provinces.select(&:supply_center).map(&:id).freeze
        unless victory_centers.is_a?(Integer) && victory_centers * 2 > @supply_centers.size && victory_centers <= @supply_centers.size
          raise InvalidInput, "\"victory_centers\" must be an Integer above half of the #{@supply_centers.size} supply centers " \
                              "and no more than all of them, got #{victory_centers.inspect}"
        end
        @victory_centers = victory_centers
        @home_centers = @powers.to_h do |power|
          [power.id, @provinces.select { |province| province.home == power.id }.map(&:id).freeze]
        end.freeze
        @armies = armies
        @fleets = fleets
        @starting_units = starting_units
        freeze
      end

      # One power.
      #
      # @param id [Symbol] a power identifier
      # @return [Power]
      # @raise [InvalidInput] when the map has no such power
      def power(id)
        @powers_by_id.fetch(id) { raise InvalidInput, "unknown power #{id.inspect}" }
      end

      # One province.
      #
      # @param id [Symbol] a province identifier
      # @return [Province]
      # @raise [InvalidInput] when the map has no such province
      def province(id)
        @provinces_by_id.fetch(id) { raise InvalidInput, "unknown province #{id.inspect}" }
      end

      # The coasts of a province: two for +bul+, +spa+ and +stp+, none for every other.
      #
      # @param province_id [Symbol] a province identifier
      # @return [Array<Symbol>]
      # @raise [InvalidInput] when the map has no such province
      def coasts(province_id)
        province(province_id).coasts
      end

      # The home centers of one power, sorted.
      #
      # @param power_id [Symbol] a power identifier
      # @return [Array<Symbol>]
      # @raise [InvalidInput] when the map has no such power
      def home_centers(power_id)
        @home_centers.fetch(power_id) { raise InvalidInput, "unknown power #{power_id.inspect}" }
      end

      # True when a unit of this type can move between the two locations in one step
      # (docs/interface.md, "Map#adjacent?"). Arguments are checked first, so a malformed
      # question raises instead of answering false.
      #
      # @param unit_type [Symbol] +:army+ or +:fleet+
      # @param from [Location] where the unit starts; an army's names no coast, a fleet's names
      #   its coast on a split-coast province
      # @param to [Location] where it would step to, under the same rule
      # @return [Boolean]
      # @raise [InvalidInput] when the unit type or a location is malformed
      def adjacent?(unit_type, from, to)
        unless %i[army fleet].include?(unit_type)
          raise InvalidInput, "unit type must be :army or :fleet, got #{unit_type.inspect}"
        end

        from_key = lookup_key(unit_type, from, "from")
        to_key = lookup_key(unit_type, to, "to")
        table = unit_type == :army ? @armies : @fleets
        table.fetch(from_key, NO_NEIGHBORS).include?(to_key)
      end

      # Internal: not part of docs/interface.md, and may change in any release.
      # The units a game starts with, which Map#starting_position turns into a TA::Position.
      # Each entry is a frozen Hash with :power, :type and :location (a TA::Location).
      # Built on each call so that no Location is made while the map is loading.
      #
      # @private
      # @return [Array<Hash>]
      def starting_units
        @starting_units.map do |u|
          { power: u[:power], type: u[:type],
            location: Location.new(province: u[:province], coast: u[:coast]) }.freeze
        end.freeze
      end

      # The position the game starts from: spring 1901, the movement phase, each power's
      # units, and each power owning its own home centers. The neutral centers are absent
      # from ownership. Built on each call: the map is frozen, and Position and Unit load after it
      # (docs/interface.md, "Map#starting_position").
      #
      # @return [Position] the position for spring 1901, in the movement phase
      def starting_position
        Position.new(
          map: id, season: :spring, year: 1901, phase: :movement,
          units: starting_units.map { |u| Unit.new(power: u[:power], type: u[:type], location: u[:location]) },
          ownership: @powers.each_with_object({}) do |power, owned|
            home_centers(power.id).each { |center| owned[center] = power.id }
          end,
          dislodged_units: [], standoffs: []
        )
      end

      private

      # An army is looked up by province alone. A fleet by province and coast.
      def lookup_key(unit_type, location, label)
        raise InvalidInput, "#{label} must be a TA::Location, got #{location.inspect}" unless location.is_a?(Location)

        if unit_type == :army
          raise InvalidInput, "an army location must not name a coast, got #{location.inspect}" if location.coast

          location.province
        else
          if location.coast.nil? && !province(location.province).coasts.empty?
            raise InvalidInput, "a fleet location on a split-coast province must name a coast, got #{location.inspect}"
          end

          [location.province, location.coast]
        end
      end

      # Last statement of the class body: everything it needs is defined above.
      @classic = from_file(DATA_PATH)
    end
  end
end
