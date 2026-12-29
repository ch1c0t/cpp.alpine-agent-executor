require "yaml"

RSpec.describe "mutation canary manifest" do
  let(:root) { File.expand_path("..", __dir__) }
  let(:config) do
    YAML.safe_load_file(File.join(root, ".mutation-canary.yml"))
  end

  it "references patches and declares expected failures" do
    mutations = config.fetch("mutations")
    expect(mutations).not_to be_empty
    mutations.each do |item|
      patch = File.join(root, item.fetch("patch"))
      expect(File.file?(patch)).to be(true)
      expect(item.fetch("allowed_files")).not_to be_empty
      expect(item.fetch("expected_failures")).not_to be_empty
    end
  end
end
