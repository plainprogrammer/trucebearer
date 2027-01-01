# Sends a new deletion code to the account's address, or writes it to the log on a server with no mail
# (docs/behavior/access.md, "Deleting an account"). Delivery is made in the request, never through a job: the code exists only
# now, and queue arguments are stored and logged. A failing mail server is one error line and the same answer for the person;
# the code simply expires.
class DeletionCodeDelivery
  # @param account [Account] the signed-in account
  # @return [void]
  # @raise [ActiveRecord::InvalidForeignKey] when the account has been deleted
  def self.call(account)
    _row, code = DeletionCode.issue!(account)
    begin
      if SignInSettings.mail_on?
        DeletionCodeMailer.code(account.email, code).deliver_now
      else
        # The account's number, so the operator can tell whose code it is without an address in the log.
        Rails.logger.info("Account deletion code for account #{account.id}: #{code}")
      end
    rescue StandardError => error
      Rails.logger.error("Deletion code mail delivery failed: #{error.class}")
    end
    nil
  end
end
