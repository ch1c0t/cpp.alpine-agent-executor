require "yaml"

RSpec.describe "reserved environment mutation" do
  it "expects every reserved variable rejection" do
    path = File.expand_path("../.mutation-canary.yml", __dir__)
    config = YAML.safe_load_file(path)
    mutation = config.fetch("mutations").find do |item|
      item.fetch("name") == "reserved-environment"
    end
    names = mutation.fetch("expected_failures").map do |item|
      item.fetch("example")
    end
    expect(names).to eq([
      "rejects LD_PRELOAD overrides",
      "rejects LD_LIBRARY_PATH overrides",
      "rejects PATH overrides",
      "rejects IFS overrides",
      "rejects ENV overrides",
      "rejects BASH_ENV overrides"
    ])
  end
end
