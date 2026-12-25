# Words for the seat page's "Check the board" section. Everything is read from the position through the readers the
# position editor's helpers already use; no order, no submitted state and no flag is read here. A unit is worded the
# same way on the order screen and the picker (docs/behavior/orders.md, "Order pickers").
module BoardCheckHelper
  # "3 units and 3 supply centers."
  def board_counts(units, centers) = "#{pluralize(units, 'unit')} and #{pluralize(centers, 'supply center')}."

  # "Fleet in Spain (SPA), south coast", and for a retreat phase's dislodged unit ", dislodged".
  def board_unit_words(unit, dislodged: false)
    parts = [ "#{unit.type.to_s.capitalize} in ", province_label(unit.location.province) ]
    parts << ", #{OrderLabelHelper::COASTS.fetch(unit.location.coast.to_s)}" if unit.location.coast
    parts << ", dislodged" if dislodged
    safe_join(parts)
  end

  # "Brest (BRE), Marseilles (MAR), Paris (PAR)"
  def board_centers_words(centers) = safe_join(centers.map { |id| province_label(id) }, ", ")
end
