# The words a closed section shows after its name. Each counts only what is drawn inside.
module FoldHelper
  include OutcomeHelper

  def own_group_first(groups, power) = raise(NotImplementedError)
  def power_summary(group, note) = raise(NotImplementedError)
  def other_powers_summary(groups, absence) = raise(NotImplementedError)
  def phases_summary(count) = raise(NotImplementedError)
  def seats_summary(seats) = raise(NotImplementedError)
  def game_change_summary(edit:, draw:, reopen:, retire:) = raise(NotImplementedError)
end
