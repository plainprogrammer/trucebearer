# The signed-in account and session of this request, if any (spec 042 D7). Reset between requests by Rails.
class Current < ActiveSupport::CurrentAttributes
  attribute :account, :session
end
