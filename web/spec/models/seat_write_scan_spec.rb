require "rails_helper"

# Spec 023 AC-3.1: a pick is saved through the one endpoint and Seat#save_orders!; nothing else in the app writes a seat's orders.
RSpec.describe "Who saves orders" do
  it "has no other write to saved orders than the orders endpoint and the reissue (AC-3.1)" do
    files = Dir.glob(Rails.root.join("app/**/*")).select { |f| File.file?(f) && !f.match?(/\.(png|svg|woff2?|ico)\z/) }
    callers = files.select { |f| File.binread(f).include?("save_orders!") }.map { |f| File.basename(f) } # views and helpers too
    expect(callers).to match_array(%w[seat.rb seat_orders_controller.rb])
  end

  # Spec 048 AC-4.13, D2: a token or a held_since is written only by Game.start!, Game#take_seat! and Game#reissue_seat! (step_in! makes an
  # unheld seat with neither), nothing clears them, and nothing deletes a seat. A text scan is a tripwire, not a proof.
  describe "who writes a seat's token and held_since (spec 048 AC-4.13)" do
    # Sessions and sign-in links (spec 042) have a token_digest column of their own; they are other tables, not a seat's.
    other_tables = %w[app/models/session.rb app/models/sign_in_link.rb].map { |path| Rails.root.join(path).to_s }
    files = Dir.glob(Rails.root.join("{app,lib}/**/*")).select { |f| File.file?(f) && !f.match?(/\.(png|svg|woff2?|ico)\z/) && !other_tables.include?(f) }
    code = ->(path) { File.binread(path).force_encoding("UTF-8").scrub.lines.reject { |line| line.strip.start_with?("#") }.join.gsub(/<%#.*?%>/m, "") }
    rel = ->(path) { path.delete_prefix("#{Rails.root}/") }
    column = /\b(?:token_digest|held_since)\b/
    # A write: the column named in a call that stores it, or assigned. A read (exists?, where, find_by, an accessor) does not match.
    write = /\b(?:create!?|new|build|update!?|update_attribute|update_columns?|update_all|assign_attributes|insert|upsert)\b[^\n]*#{column}|#{column}\s*=[^=~>]/
    game = code.call(Rails.root.join("app/models/game.rb").to_s)
    body = ->(name) { game[/^  def (?:self\.)?#{Regexp.escape(name)}(?=[\s(]).*?\n  end\n/m].to_s }
    allowed = %w[start! take_seat! reissue_seat! step_in!].to_h { |name| [ name, body.call(name) ] }

    it "writes them only in game.rb, and there only in start!, take_seat!, reissue_seat! and step_in!" do
      expect(files.select { |f| code.call(f).match?(write) }.map(&rel)).to eq([ "app/models/game.rb" ])
      rest = allowed.values.reduce(game) { |text, method| method.empty? ? text : text.sub(method, "") }
      expect(rest).not_to match(write)
      %w[start! take_seat! reissue_seat!].each { |name| expect(allowed.fetch(name)).to match(/held_since/), name }
      expect(allowed.fetch("start!")).to match(/token_digest/)
      expect(allowed.fetch("take_seat!")).to match(/token_digest/)
      expect(allowed.fetch("reissue_seat!")).to match(/token_digest/)
    end

    it "never clears them, writes them in bulk, or deletes a seat" do
      outside = files.map { |f| [ rel.call(f), code.call(f) ] }.map { |path, text| [ path, allowed.values.reduce(text) { |t, method| method.empty? ? t : t.sub(method, "") } ] }

      outside.each do |path, text|
        expect(text).not_to match(/\b(?:create!?|new|build|update!?|insert|upsert|assign_attributes)\b[^\n]*\b(?:token_digest|held_since):\s*nil|#{column}\s*=\s*nil/), path
        expect(text).not_to match(/update_columns?\b[^\n]*#{column}|update_all\b[^\n]*#{column}/), path
        expect(text).not_to match(/\b(?:seats|Seat)\.(?:destroy|delete)/), path
      end
    end

    it "control: the patterns catch the writes they are there to stop and let the reads through" do
      [ "seats.create!(power: p, token_digest: x)", "seat.update!(held_since: Time.current)", "seat.token_digest = nil", "Seat.update_all(held_since: nil)", "seat.update!(held_since: nil)" ]
        .each { |line| expect(line).to match(write), line }
      [ "Seat.exists?(id: id, token_digest: token_digest)", "seats.where.not(held_since: nil)", "held_since.present?", "seat.token_digest == x" ]
        .each { |line| expect(line).not_to match(write), line }
      expect("seats.destroy_all").to match(/\b(?:seats|Seat)\.(?:destroy|delete)/)
      expect("cookies.delete(:x)").not_to match(/\b(?:seats|Seat)\.(?:destroy|delete)/)
    end
  end
end
