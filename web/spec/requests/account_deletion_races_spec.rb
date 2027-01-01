require "rails_helper"

# An account deleted while a request of its own is running. The request passed its page's checks, the deletion commits on
# another connection, and the write that follows stores nothing and answers as to a signed-out browser
# (docs/behavior/access.md, "Deleting an account"). They are requests because a request runs with the query cache on.
RSpec.describe "A request whose account is deleted under it", type: :request do
  # With the fixture transaction on, both threads would share one connection, and the other thread's write would empty the cache.
  self.use_transactional_tests = false

  after do
    [ Handover, Draw, Reopening, StepIn, Reissue, Submission, SavedOrder, Phase, Seat, Game,
      Invitation, Session, Passkey, PasskeyChallenge, SignInLink, DeletionCode, Account ].each(&:delete_all)
  end

  let(:ann) { make_account(email: "ann@example.org") }
  let(:bob) { make_account(email: "bob@example.org") }
  let(:phone) { sign_in_session(ann).first }

  def delete_now(account, **options)
    id = account.id
    Thread.new { ActiveRecord::Base.connection_pool.with_connection { AccountDeletion.run!(Account.find(id), **options) } }.join
    @deleted = true
  end

  # Deletes `account` just before the write, which then runs as it would.
  def delete_before(stub, account = ann, **options)
    stub.and_wrap_original do |original, *args, **keywords, &block|
      expect(ActiveRecord::Base.connection.query_cache_enabled).to be(true) # without the cache this example would prove nothing
      delete_now(account, **options) unless @deleted
      original.call(*args, **keywords, &block)
    end
  end

  def expect_signed_out(session = phone)
    expect(@deleted).to be(true), "the write was never reached"
    expect(session.response).to have_http_status(:see_other)
    expect(redirect_path(session)).to eq("/sign-in")
    expect(session.cookies["account_session"]).to be_blank
    expect(Account.where(id: ann.id)).to be_empty
  end

  def game_of(account, power = "england") = Game.start!(host: account, power: power).game

  def claimed(game, power, account) = game.take_seat!(power).first.tap { |seat| seat.claim_by(account) }.reload

  # The request read the game while the account hosted it, and the hand-over moves the host's own seat elsewhere before
  # the seat page asks which seat that is. The former host's own seat must not look like someone else's.
  it "keeps the former host's seat cookie when the game is handed on while their seat page is drawn" do
    phone.post "/games", params: { power: "england" }
    game = Game.find_by!(host_account_id: ann.id)
    claimed(game, "france", bob)

    delete_before(allow_any_instance_of(Game).to(receive(:host_seat)), choices: { game.public_id => "france" }, settle: 0)
    phone.get "/games/#{game.public_id}"

    expect(@deleted).to be(true), "the host's own seat was never asked for"
    expect(phone.cookies["seat_#{game.public_id}"]).to be_present
    phone.get "/games/#{game.public_id}"
    expect(Nokogiri::HTML5(phone.response.body).at_css("h1").text).to eq("You hold England")
  end

  describe "what the phone is afterwards" do
    it "still opens a claimed seat by its cookie, and a browser without the cookie does not" do
      game = game_of(bob)
      seat, token = game.take_seat!("france")
      seat.claim_by(ann)
      phone.get "/games/#{game.public_id}/seat-link", params: { token: token }

      delete_now(ann)

      phone.get "/games/#{game.public_id}"
      expect(Nokogiri::HTML5(phone.response.body).at_css("h1").text).to eq("You hold France")
      other = open_session
      other.get "/games/#{game.public_id}"
      expect(other.response).to have_http_status(:not_found)
    end

    it "signs in again with the same address as a new account with nothing" do
      claimed(game_of(bob), "france", ann)
      ann.update!(host_invited_at: Time.current)
      delete_now(ann)

      _row, token, _code = SignInLink.issue!("ann@example.org")
      browser = open_session
      browser.post "/sign-in/link", params: { token: token }

      again = Account.find_by!(email: "ann@example.org")
      expect(again.created_at).to be > ann.created_at
      expect([ again.claimed_seats.count, again.hosted_games.count, again.passkeys.count, again.host_right? ]).to eq([ 0, 0, 0, false ])
    end
  end

  # The deletion asked for from the pages. Each other action commits after the page's own checks and before the write it
  # guards, so what answers is the check under the lock.
  describe "deleting from the pages" do
    # Runs `action` on another connection just before the stubbed call, once.
    def meanwhile(stub, &action)
      stub.and_wrap_original do |original, *args, **keywords, &block|
        unless @acted # the other action calls some of these methods itself
          expect(ActiveRecord::Base.connection.query_cache_enabled).to be(true)
          @acted = true
          Thread.new { ActiveRecord::Base.connection_pool.with_connection { action.call } }.join
        end
        original.call(*args, **keywords, &block)
      end
    end

    def code = @code ||= DeletionCode.issue!(ann).last

    def send_deletion(choices = {})
      phone.post "/account/delete", params: { deletion_code: code, choice: choices }.compact_blank
      expect(@acted).to be(true), "the other action never ran"
    end

    def gone! = AccountDeletion.run!(Account.find(ann.id), settle: 0)

    def expect_refused
      expect(phone.response).to have_http_status(:unprocessable_content)
      expect(Account.where(id: ann.id)).to exist
      Nokogiri::HTML5(phone.response.body)
    end

    def offered(document) = document.css("input[type=radio]").map { |radio| radio["value"] }

    def expect_sent_to_sign_in
      expect([ phone.response.status, redirect_path(phone) ]).to eq([ 303, "/sign-in" ])
      expect(phone.cookies["account_session"]).to be_blank
    end

    let(:hosted) { game_of(ann).tap { |game| claimed(game, "france", bob) } }
    let(:choice) { { hosted.public_id => "france" } }

    before do
      code
      phone
    end

    it "answers a second sending of the code as signed out when the first lands before the code is checked" do
      meanwhile(allow(DeletionCode).to(receive(:right?))) { gone! }

      send_deletion

      expect_sent_to_sign_in
    end

    it "answers it as signed out when the first lands between the check and the write" do
      meanwhile(allow(AccountDeletion).to(receive(:run!))) { gone! }

      send_deletion

      expect_sent_to_sign_in
    end

    {
      "releases their seat" => ->(seat) { seat.update!(account_id: nil) },
      "has their seat reissued" => ->(seat) { seat.game.reissue_seat!(seat) },
      "deletes their own account" => ->(seat) { AccountDeletion.run!(Account.find(seat.account_id), settle: 0) }
    }.each do |what, action|
      it "is refused, and offers that power no more, when the chosen player #{what}" do
        seat = hosted.seats.find_by!(power: "france")
        choice
        meanwhile(allow(AccountDeletion).to(receive(:run!))) { action.call(Seat.find(seat.id)) }

        send_deletion(choice)

        expect(offered(expect_refused)).to eq([ "retire" ])
        expect(hosted.reload.host_account_id).to eq(ann.id)
      end
    end

    it "is refused when the account starts a new game meanwhile" do
      meanwhile(allow(AccountDeletion).to(receive(:run!))) { Game.start!(host: Account.find(ann.id), power: "italy") }

      send_deletion

      expect(expect_refused.at_css(".banner--danger[role=alert]").text).to eq("Error: Something changed. Check your choices.")
    end

    it "is refused when a finished game is reopened meanwhile" do
      game = game_of(ann)
      game.current_phase.reveal!
      game.declare_draw!(1)
      meanwhile(allow(AccountDeletion).to(receive(:run!))) { Game.find(game.id).reopen_latest!(1) }

      send_deletion

      expect(offered(expect_refused)).to eq([ "retire" ])
      expect(game.reload.host_account_id).to eq(ann.id)
    end

    it "ignores the choice for a game that ended meanwhile, and deletes" do
      choice
      meanwhile(allow(AccountDeletion).to(receive(:run!))) { Game.find(hosted.id).retire! }

      send_deletion(choice)

      expect([ phone.response.status, redirect_path(phone) ]).to eq([ 303, "/" ])
      expect(hosted.reload.host_account_id).to be_nil
    end

    it "is refused as the only admin when the other admin goes meanwhile" do
      ann.make_admin!
      other = make_account(email: "root@example.org", admin: true)
      meanwhile(allow(AccountDeletion).to(receive(:run!))) { AccountDeletion.run!(Account.find(other.id), settle: 0) }

      send_deletion

      expect(expect_refused.css("main").text).to include("You're the only admin of this server.")
    end

    it "is refused, as a form must be answered, when the account becomes the only admin meanwhile" do
      meanwhile(allow(AccountDeletion).to(receive(:run!))) { Account.find(ann.id).make_admin! }

      send_deletion

      expect_refused
    end

    it "sends no code, and signs out, when the account goes while one is asked for" do
      meanwhile(allow(DeletionCodeDelivery).to(receive(:call))) { gone! }

      with_mail_on { phone.post "/account/delete/code" }

      expect_sent_to_sign_in
      expect(ActionMailer::Base.deliveries).to be_empty
    end
  end

  it "makes no game" do
    phone
    delete_before(allow(Game).to receive(:start!))

    expect { phone.post "/games", params: { power: "england" } }.not_to change(Game, :count)

    expect_signed_out
  end

  it "claims no seat" do
    game = game_of(bob)
    seat, token = game.take_seat!("france")
    phone.get "/games/#{game.public_id}/seat-link", params: { token: token }
    delete_before(allow_any_instance_of(Seat).to receive(:claim_by))

    phone.post "/games/#{game.public_id}/seat/claim"

    expect_signed_out
    expect(seat.reload.account_id).to be_nil
  end

  it "claims no playtest game" do
    legacy = legacy_game
    phone
    delete_before(allow(Game).to receive(:claim!))

    phone.post "/games/#{legacy.game.public_id}/host-link", params: { token: legacy.host_token }

    expect_signed_out
    expect(legacy.game.reload).to be_claimable
  end

  it "accepts no invitation" do
    row, token = Invitation.make!(sent_by: make_account(email: "root@example.org", admin: true))
    phone
    delete_before(allow_any_instance_of(Invitation).to receive(:accept!))

    phone.post "/invitation", params: { token: token }

    expect_signed_out
    expect(row.reload.redeemed_at).to be_nil
  end

  it "makes no invitation for an admin who has gone" do
    ann.make_admin!
    make_account(email: "root@example.org", admin: true)
    phone
    delete_before(allow(Invitation).to receive(:make!))

    expect { phone.post "/admin/invitations/link" }.not_to change(Invitation, :count)

    expect(@deleted).to be(true)
    expect(phone.response).to have_http_status(:not_found)
  end

  describe "a passkey" do
    def refused?(browser) = browser.response.status == 422 && JSON.parse(browser.response.body) == { "error" => "refused" }

    it "signs nobody in" do
      register_passkey(phone)
      browser = open_session
      _options, assertion = sign_in_assertion(browser)
      allow(Passkey).to receive(:authenticate).and_wrap_original do |original, **keywords|
        original.call(**keywords).tap { delete_now(ann) } # the assertion was good, and the account went just after
      end

      post_assertion(browser, assertion)

      expect(refused?(browser)).to be(true)
      expect(Session.count).to eq(0)
      expect(browser.cookies["account_session"]).to be_blank
    end

    it "is not registered" do
      _options, attestation = passkey_attestation(phone)
      delete_before(allow(Passkey).to receive(:register!))

      post_passkey(phone, attestation)

      expect(refused?(phone)).to be(true)
      expect(Passkey.count).to eq(0)
    end

    it "is answered in JSON when the write finds the account gone" do
      _options, attestation = passkey_attestation(phone)
      allow(Passkey).to receive(:register!) do
        delete_now(ann)
        raise Account::Gone
      end

      post_passkey(phone, attestation)

      expect(phone.response).to have_http_status(:unauthorized)
      expect(JSON.parse(phone.response.body)).to eq("error" => "signed_out")
    end
  end

  describe "a sign-in link or code asked for before the deletion" do
    it "no longer works and makes no account" do
      ann
      _row, token, _code = SignInLink.issue!("ann@example.org")
      delete_now(ann)

      expect { open_session.post "/sign-in/link", params: { token: token } }.not_to change(Account, :count)
    end

    it "gives a session that goes with the account when it was used first" do
      ann
      _row, token, _code = SignInLink.issue!("ann@example.org")
      browser = open_session
      browser.post "/sign-in/link", params: { token: token }

      delete_now(ann)

      browser.get "/account"
      expect(redirect_path(browser)).to eq("/sign-in")
    end
  end

  describe "with the deletion retiring or handing on the game it hosts" do
    let(:game) { game_of(ann) }
    let(:base) { "/games/#{game.public_id}/host" }

    def stranger?
      expect(@deleted).to be(true), "the write was never reached"
      expect(phone.response).to have_http_status(:not_found)
    end

    it "reveals nothing" do
      delete_before(allow_any_instance_of(Phase).to(receive(:reveal!)), choices: { game.public_id => "retire" })

      phone.post "#{base}/phases/1/reveal"

      stranger?
      expect(game.phases.reload.map(&:revealed_at)).to eq([ nil ])
    end

    it "declares no draw" do
      game.current_phase.reveal!
      delete_before(allow_any_instance_of(Game).to(receive(:declare_draw!)), choices: { game.public_id => "retire" })

      phone.post "#{base}/phases/1/draw"

      stranger?
      expect(Draw.count).to eq(0)
    end

    it "reopens nothing in a finished game it left with no host" do
      game.current_phase.reveal!
      game.declare_draw!(1)
      delete_before(allow_any_instance_of(Game).to receive(:reopen_latest!))

      phone.post "#{base}/phases/1/reopen"

      stranger?
      expect([ Draw.count, Reopening.count, game.phases.count ]).to eq([ 1, 0, 1 ])
    end

    it "lets the new host release their claim, and refuses the former host's reissue" do
      france = claimed(game, "france", bob)
      delete_before(allow_any_instance_of(Game).to(receive(:reissue_seat!)), choices: { game.public_id => "france" })

      phone.post "#{base}/seats/france/reissue"

      stranger?
      expect(france.reload.account_id).to eq(bob.id)
      new_host = sign_in_session(bob).first
      new_host.delete "/account/seats/#{game.public_id}"
      expect(france.reload.account_id).to be_nil
      expect(game.reload.host_account_id).to eq(bob.id)
    end
  end

  it "raises any other foreign-key error for an account that is there" do
    phone
    allow(Game).to receive(:start!).and_raise(ActiveRecord::InvalidForeignKey, "another table")

    expect { phone.post "/games", params: { power: "england" } }.to raise_error(ActiveRecord::InvalidForeignKey)
  end
end
