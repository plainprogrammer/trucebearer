# What a seat can build on one home center, as the picker's one step. The choices are exactly the builds
# RulesEngine.legal_builds gives for that province, each a save of the order's hash form; the model names no gem class. Like
# OrderChoices, step(draft) says which page the draft leads to, or nil when it names no legal choice.
class BuildChoices
  COAST_WORDS = { "nc" => "North coast", "sc" => "South coast", "ec" => "East coast" }.freeze

  # ordered: whether the seat has a saved build for this province (it decides whether "No build here" is offered).
  def initialize(position, power, province, ordered:)
    @province = province
    @ordered = ordered
    @orders = RulesEngine.legal_builds(position, power).map(&:to_h).select { |hash| hash["at"] == province }
  end

  # draft: a Hash of Strings. A build is one step, so only the empty draft leads anywhere.
  def step(draft)
    return nil unless draft.empty? && @orders.any?

    choices = @orders.map { |hash| OrderChoices::Choice.new(words(hash), nil, nil, nil, JSON.generate(hash)) }
    choices << OrderChoices::Choice.new("No build here", nil, nil, nil, "") if @ordered
    OrderChoices::Step.new(title: "What to build?", trail: [], parts: [ OrderChoices::Part.new(nil, choices) ], back: nil)
  end

  private

  # "Army", "Fleet", "Fleet, south coast"
  def words(hash)
    type = hash["unit_type"].to_s.capitalize
    hash["coast"] ? "#{type}, #{COAST_WORDS.fetch(hash['coast']).downcase}" : type
  end
end
