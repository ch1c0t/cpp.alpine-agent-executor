require "yaml"

RSpec.describe "C++ mutation manifest" do
  let(:config) do
    YAML.safe_load_file(
      File.expand_path("../.mutation-canary.yml", __dir__)
    )
  end

  it "expects the correct outcomes for all CI jobs" do
    expect(config.fetch("github").fetch("jobs")).to eq(
      "build / build" => "success",
      "rspec / rspec" => "success",
      "acceptance / rspec" => "failure"
    )
  end

  it "uses unique names and expected examples" do
    items = config.fetch("mutations")
    names = items.map { |item| item.fetch("name") }
    expect(names.uniq).to eq(names)
    items.each do |item|
      failures = item.fetch("expected_failures")
      examples = failures.map { |failure| failure.fetch("example") }
      expect(examples).not_to be_empty
      expect(examples.uniq).to eq(examples)
      failures.each do |failure|
        expect(failure.fetch("assertion")).not_to be_empty
      end
    end
  end
end
