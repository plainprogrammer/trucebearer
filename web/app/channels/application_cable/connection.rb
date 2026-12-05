# The cable connection says which account the browser is signed in as, from the same signed cookie a request reads, and does nothing else:
# it never refuses a connection (a guest or a signed-out browser connects with no account, so the status and results streams work as
# they always did), and it writes nothing, not even the session's last-seen time. HostFlagsChannel is the one reader of what it
# identifies. The identity is the one at the handshake: a browser that signs in or out ends its document's socket or leaves the
# document, so its next socket carries the new cookie (docs/behavior/live-updates.md, "The host-flag stream").
module ApplicationCable
  class Connection < ActionCable::Connection::Base
    identified_by :account_id

    def connect
      self.account_id = Session.find_live(cookies.signed[Authentication::COOKIE])&.account_id
    end
  end
end
