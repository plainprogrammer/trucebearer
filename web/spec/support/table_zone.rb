# Examples that read a day or a time as the table does: the zone is the default (UTC) unless the example names one, and what it
# named is put back afterwards, so a zone set in one example never leaks into the next (SignInEnv#with_env restores only its own list).
RSpec.shared_context "with the default table zone" do
  around do |example|
    original = ENV["TRUCEBEARER_TIME_ZONE"]
    ENV["TRUCEBEARER_TIME_ZONE"] = nil
    example.run
  ensure
    ENV["TRUCEBEARER_TIME_ZONE"] = original
  end
end
