require "rails_helper"

RSpec.describe "Root page", type: :request do
  it "responds with success on GET / and keeps its own content (AC-6.6)" do
    get "/"

    expect(response).to have_http_status(:ok)
    body = Nokogiri::HTML5(response.body)
    expect(body.at_css("h1").text).to eq("Trucebearer")
    expect(body.at_css("main p").text).to eq("Enter secret orders on your phone and have each turn adjudicated.")
  end

  it "links a signed-in browser to creating and joining a game (AC-1.1, FR-1)" do
    phone, = sign_in_session(make_account)
    phone.get "/"

    body = Nokogiri::HTML5(phone.response.body)
    expect(body.at_css("main a.button[href='/games/new']").text).to eq("Create a game")
    expect(body.at_css("main a.button.button--secondary[href='/join']").text).to eq("Join a game")
  end

  it "links a signed-out browser to signing in to host, and to joining a game (spec 043 D6)" do
    get "/"

    body = Nokogiri::HTML5(response.body)
    expect(body.at_css("main a.button[href='/sign-in']").text).to eq("Sign in to host a game")
    expect(body.at_css("main a.button[href='/games/new']")).to be_nil
    expect(body.at_css("main a.button.button--secondary[href='/join']").text).to eq("Join a game")
  end
end
