# Counts the database queries a block makes, leaving out schema lookups, transaction statements and cached answers.
module QueryCounting
  def queries_during
    queries = []
    counter = ->(*, payload) { queries << payload[:sql] unless payload[:cached] || %w[ SCHEMA TRANSACTION ].include?(payload[:name]) }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { yield }
    queries.size
  end
end

RSpec.configure { |config| config.include QueryCounting, type: :request }
