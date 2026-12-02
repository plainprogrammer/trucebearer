# frozen_string_literal: true

module Trucebearer
  module Adjudicator
    # The nine orders: six movement orders, the two retreat-phase orders and the adjustment-phase
    # build. Each is a Data class with the fields power and at (a province field) first, then its
    # own. Storable: the hash form carries format.
    module Order
      TYPES = {}

      # Internal: the coasts any province has, for reading a "coast" from a hash form.
      COASTS = Map.classic.provinces.flat_map(&:coasts).uniq.freeze

      # Rebuilds an order from its hash form, choosing the class from +"type"+
      # (docs/interface.md, "TA::Order").
      #
      # @param hash [Hash] the hash form +to_h+ gives, with string keys and a +"format"+
      # @return [Order::Hold, Order::Move, Order::MoveViaConvoy, Order::SupportHold, Order::SupportMove,
      #   Order::Convoy, Order::Retreat, Order::Disband, Order::Build]
      # @raise [InvalidInput] when +"type"+ is missing or unknown, or the hash is malformed
      def self.from_h(hash)
        Shape.hash!(hash, "order")
        raise InvalidInput, "missing key \"type\"" unless hash.key?("type")

        klass = TYPES[hash["type"]]
        raise InvalidInput, "unknown order type #{hash["type"].inspect}" unless klass

        klass.from_h(hash)
      end

      # Internal: builds one order class. Called only below.
      def self.define(type, *own_fields, defaults: {})
        klass = Data.define(:power, :at, *own_fields)
        klass.class_eval do
          include Shape::Marshalable
          define_method(:initialize) do |**given|
            super(**defaults.merge(given))
            Order.validate!(self)
          end
          define_method(:to_h) { Order.hash_form(type, self) }
          define_singleton_method(:from_h) { |hash| Order.build(self, type, hash) }
        end
        TYPES[type] = klass
      end
      private_class_method :define

      # Internal: checks every field of a built order. The ordered unit and the
      # destination are the only fields that are not province fields.
      #
      # @private
      def self.validate!(order)
        order.class.members.each do |name|
          value = order.public_send(name)
          case name
          when :power then Shape.symbol_of(value, Shape::POWERS, "power", "power")
          when :destination then Shape.instance_of!(value, Location, "destination")
          when :unit_type then Shape.symbol_of(value, Shape::UNIT_TYPES, "unit_type", "unit type")
          when :coast then check_coast!(order, value)
          else Shape.symbol_of(value, Shape::PROVINCES, name.to_s, "province")
          end
        end
      end

      # Internal: a build's coast is nil or a coast its province has (as a Location checks).
      #
      # @private
      def self.check_coast!(order, value)
        return if value.nil?
        raise InvalidInput, "\"coast\" must be a Symbol or nil, got #{value.inspect}" unless value.is_a?(Symbol)
        return if Map.classic.coasts(order.at).include?(value)

        raise InvalidInput, "province #{order.at.inspect} has no coast #{value.inspect}"
      end

      # Internal: the hash form of an order, "format" and "type" first.
      #
      # @private
      def self.hash_form(type, order)
        fields = order.class.members.to_h do |name|
          value = order.public_send(name)
          [name.to_s, case value when Symbol then value.to_s when nil then nil else value.to_h end]
        end
        { "format" => Shape::FORMAT, "type" => type }.merge(fields)
      end

      # Internal: the from_h every class shares. Checked in this order: format, type,
      # the key set, then each field in field order.
      #
      # @private
      def self.build(klass, type, hash)
        Shape.format!(hash)
        raise InvalidInput, "missing key \"type\"" unless hash.key?("type")
        raise InvalidInput, "expected order type #{type.inspect}, got #{hash["type"].inspect}" unless hash["type"] == type

        Shape.keys!(hash, %w[format type] + klass.members.map(&:to_s))
        values = klass.members.to_h { |name| [name, field_from(name, hash[name.to_s])] }
        klass.new(**values)
      end

      #
      # @private
      def self.field_from(name, value)
        case name
        when :power then Shape.text_of(value, Shape::POWERS, "power", "power")
        when :destination then Location.from_h(value)
        when :unit_type then Shape.text_of(value, Shape::UNIT_TYPES, "unit_type", "unit type")
        when :coast then value.nil? ? nil : Shape.text_of(value, COASTS, "coast", "coast")
        else Shape.text_of(value, Shape::PROVINCES, name.to_s, "province")
        end
      end

      # An order for a unit to hold. Fields: +power+ (Symbol) and +at+ (the unit's province, Symbol).
      # Every order class has these two and carries +format+ in its hash form; +new+ takes keywords
      # and symbols, +from_h+ strings (docs/interface.md, "TA::Order::Hold").
      Hold = define("hold")

      # An order to move. Adds +destination+ (a {Location}, the only location field of the movement
      # orders; a fleet names its coast on a split-coast province) (docs/interface.md, "TA::Order::Move").
      Move = define("move", :destination)

      # An order for an army to move to a neighboring province by sea. Adds +to+ (a province)
      # (docs/interface.md, "TA::Order::MoveViaConvoy").
      MoveViaConvoy = define("move_via_convoy", :to)

      # An order to support a unit that holds. Adds +target+ (the supported province)
      # (docs/interface.md, "TA::Order::SupportHold").
      SupportHold = define("support_hold", :target)

      # An order to support a move. Adds +from+ and +to+ (provinces, never coasts)
      # (docs/interface.md, "TA::Order::SupportMove").
      SupportMove = define("support_move", :from, :to)

      # An order for a fleet to convoy an army. Adds +from+ and +to+ (the army's provinces)
      # (docs/interface.md, "TA::Order::Convoy").
      Convoy = define("convoy", :from, :to)

      # An order for a dislodged unit to retreat. Adds +destination+ (a {Location})
      # (docs/interface.md, "TA::Order::Retreat").
      Retreat = define("retreat", :destination)

      # An order to disband a unit, in a retreat or an adjustment phase
      # (docs/interface.md, "TA::Order::Disband").
      Disband = define("disband")

      # An order to build a unit in an adjustment phase. Adds +unit_type+ (+:army+ or +:fleet+) and
      # +coast+ (a coast of +at+, or nil; a fleet on a split-coast province names one)
      # (docs/interface.md, "TA::Order::Build").
      Build = define("build", :unit_type, :coast, defaults: { coast: nil })

      TYPES.freeze
      private_constant :TYPES, :COASTS
    end
  end
end
