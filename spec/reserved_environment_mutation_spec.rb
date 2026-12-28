require_relative "../lib/check_mutation_pr"

RSpec.describe "reserved environment mutation" do
  it "expects every reserved variable rejection" do
    names = CheckMutationPR::MUTATIONS.fetch(
      "reserved-environment"
    ).fetch(:expected_failures).map do |item|
      item.fetch(:example)
    end
    expected = [
      "rejects LD_PRELOAD overrides",
      "rejects LD_LIBRARY_PATH overrides",
      "rejects PATH overrides",
      "rejects IFS overrides",
      "rejects ENV overrides",
      "rejects BASH_ENV overrides"
    ]
    expect(names).to eq(expected)
  end
end
