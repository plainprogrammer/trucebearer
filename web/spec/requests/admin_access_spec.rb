require "rails_helper"

# Anyone but an admin gets the stranger response on every admin route, so the area cannot be told from a page that does not
# exist (docs/behavior/secrecy.md, "The stranger response").
RSpec.describe "Who reaches the admin area", type: :request do
  around { |example| with_mail_on { example.run } }

  let(:admin) { make_admin }
  let!(:invitation) { Invitation.make!(sent_by: admin, email: "bob@example.org").first }

  before { ActionMailer::Base.deliveries.clear }

  def strangers
    created = create_game
    holder = open_session.tap { |s| s.post "/join/#{created.game.join_code}/seat", params: { power: "france" } }
    {
      "signed out" => open_session,
      "signed in" => sign_in_session(make_account(email: "someone@example.org")).first,
      "a game's host" => created.session,
      "a seat holder" => holder,
      "a forged account cookie" => open_session.tap { |s| s.cookies["account_session"] = "junk" }
    }
  end

  def state = [ Invitation.order(:id).map(&:attributes), Account.order(:id).pluck(:admin, :host_invited_at), ActionMailer::Base.deliveries.size ]

  def paths(path, existing)
    return [ path ] unless path.include?(":id")

    [ existing, 999_999, "abc", "#{existing}abc", "1.json" ].map { |id| path.sub(":id", id.to_s) }
  end

  it "answers every admin route with the stranger response, and writes and sends nothing" do
    expect(admin_routes).not_to be_empty
    everyone = strangers
    before = state

    everyone.each do |who, session|
      session.get "/games/#{GameFlow::MISSING_ID}"
      reference = comparable(session.response, GameFlow::MISSING_ID)

      admin_routes.each do |verb, path|
        paths(path, invitation.id).each do |requested|
          session.public_send(verb, requested, params: { email: "carol@example.org" })
          expect(comparable(session.response, GameFlow::MISSING_ID)).to eq(reference), "#{who}: #{verb} #{requested}"
        end
      end
    end
    expect(state).to eq(before)
  end

  it "stays the stranger response however often it is asked, so no limit tells the routes apart" do
    [ open_session, sign_in_session(make_account(email: "someone@example.org")).first ].each do |session|
      session.get "/games/#{GameFlow::MISSING_ID}"
      reference = comparable(session.response, GameFlow::MISSING_ID)

      25.times do
        session.post "/admin/invitations/link"
        session.post "/admin/invitations/email", params: { email: "carol@example.org" }
      end

      expect(comparable(session.response, GameFlow::MISSING_ID)).to eq(reference)
    end
  end

  # The query of an address is anyone's to write, so it must never pick the cookie a stranger page deletes.
  it "keeps a valid game cookie, whatever game the address's query names" do
    created = create_game
    holder = open_session
    holder.post "/join/#{created.game.join_code}/seat", params: { power: "france" }
    id = created.game.public_id

    [ "/admin", "/admin/games", "/admin/invitations/#{invitation.id}/withdraw" ].each do |path|
      holder.get "#{path}?public_id=#{id}"
      expect(holder.response).to have_http_status(:not_found), path
      expect(cookie_lines(holder.response).grep(/\Aseat_/)).to be_empty, path
    end
    holder.get "/games/#{id}"
    expect(holder.response).to have_http_status(:ok)
  end

  describe "a forged form" do
    around do |example|
      original = ActionController::Base.allow_forgery_protection
      example.run
    ensure
      ActionController::Base.allow_forgery_protection = original
    end

    def outcome(session, verb, path)
      session.public_send(verb, path, params: { email: "carol@example.org" })
      session.response.status
    rescue ActionController::InvalidAuthenticityToken
      422
    end

    it "is refused alike for an admin and for anyone, changing nothing" do
      phones = [ admin_phone(admin), open_session ]
      ActionController::Base.allow_forgery_protection = true
      before = state

      admin_routes.reject { |verb, _path| verb == :get }.each do |verb, path|
        requested = path.sub(":id", invitation.id.to_s)
        expect(phones.map { |phone| outcome(phone, verb, requested) }).to eq([ 422, 422 ]), "#{verb} #{requested}"
      end
      expect(state).to eq(before)
    end
  end

  it "gives an admin nothing on another account's game" do
    created = create_game
    created.game.take_seat!("france")
    phone = admin_phone(admin)
    id = created.game.public_id

    phone.get "/games/#{GameFlow::MISSING_ID}"
    reference = comparable(phone.response, GameFlow::MISSING_ID)
    [ "", "/host", "/history", "/phases/1/orders", "/host/close", "/host/seats/france/reissue" ].each do |suffix|
      phone.get "/games/#{id}#{suffix}"
      expect(comparable(phone.response, id)).to eq(reference), suffix
    end
  end

  it "takes no admin mark from any request" do
    someone = make_account(email: "someone@example.org")
    mine = sign_in_session(someone).first
    theirs = admin_phone(admin)

    [ mine, theirs ].each do |session|
      session.patch "/account", params: { admin: "1", account: { admin: "1" }, name: "Sam" }
      admin_routes.reject { |verb, _path| verb == :get }.each do |verb, path|
        session.public_send(verb, path.sub(":id", invitation.id.to_s), params: { admin: "1", account: { admin: "1" }, email: "carol@example.org" })
      end
      session.post "/invitation", params: { token: "x", admin: "1" }
    end

    expect(Account.order(:id).where(admin: true)).to eq([ admin ])
    expect(someone.reload.admin).to be(false)
  end

  # The mark is written by two methods of the model, and only the rake tasks call them.
  it "writes the admin mark in one place, called only from the rake tasks" do
    files = Dir.glob(Rails.root.join("{app,lib}/**/*.{rb,rake,erb}"))
    relative = ->(path) { path.delete_prefix("#{Rails.root}/") }
    code = ->(path) { File.readlines(path).reject { |line| line.strip.start_with?("#") }.join }
    write = /\b(?:create!?|new|update!?|update_columns?|update_all|update_attribute|assign_attributes|insert|upsert)\b[^\n]*\badmin:|\.admin\s*=(?!=)/

    expect(files.select { |path| code.call(path).match?(write) }.map(&relative)).to eq([ "app/models/account.rb" ])
    callers = files.select { |path| code.call(path).match?(/(?:make|remove)_admin!/) }.map(&relative)
    expect(callers).to match_array([ "app/models/account.rb", "lib/tasks/admins.rake" ])
  end
end
