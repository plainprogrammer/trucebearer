# The signed-in account and session of this request, if any. Reset between requests by Rails.
class Current < ActiveSupport::CurrentAttributes
  attribute :account, :session
end
