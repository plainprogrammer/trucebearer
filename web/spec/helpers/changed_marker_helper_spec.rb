require "rails_helper"

# Spec 047 D11: the sentence above the results of a phase revealed again.
RSpec.describe ChangedMarkerHelper, type: :helper do
  let(:phase) { instance_double(Phase, revealed_at: Time.utc(2026, 12, 1, 20, 52)) }

  def results(changed:, taken_out:)
    instance_double(PhaseResults, phase: phase, changed_count: changed, taken_out_count: taken_out,
                                  reopening: instance_double(Reopening, created_at: Time.utc(2026, 12, 1, 20, 47)))
  end

  def sentence(**counts) = helper.changed_marker_sentence(results(**counts)).to_str.gsub(/<[^>]+>/, "")

  it "says when the phase was reopened and revealed again, and how many results changed" do
    expect(sentence(changed: 2, taken_out: 0)).to eq("The host reopened this phase at 8:47 PM UTC and revealed it again at 8:52 PM UTC. 2 results changed.")
    expect(sentence(changed: 1, taken_out: 0)).to end_with("1 result changed.")
  end

  it "says how many orders were taken out, and says both when both happened" do
    expect(sentence(changed: 0, taken_out: 1)).to end_with("1 order was taken out.")
    expect(sentence(changed: 1, taken_out: 2)).to end_with("1 result changed. 2 orders were taken out.")
  end

  it "says nothing changed when neither did" do
    expect(sentence(changed: 0, taken_out: 0)).to end_with("Nothing changed.")
  end
end
