# Deletes an account and keeps every game (docs/behavior/access.md, "Deleting an account").
class AccountDeletion
  # The choice that retires a running game instead of handing it on.
  RETIRE = "retire".freeze

  # A deletion that is refused. reason is :only_admin or :choices.
  class Refused < StandardError
    attr_reader :reason

    def initialize(reason)
      @reason = reason
      super(reason.to_s)
    end
  end

  def self.run!(account, choices: {}) = raise(NotImplementedError)
end
