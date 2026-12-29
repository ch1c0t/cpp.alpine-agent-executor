require "open3"
require "yaml"

RSpec.describe "C++ mutation patches" do
  let(:root) { File.expand_path("..", __dir__) }
  let(:items) do
    YAML.safe_load_file(File.join(root, ".mutation-canary.yml"))
      .fetch("mutations")
  end

  it "changes only each mutation's declared files" do
    items.each do |item|
      output, status = Open3.capture2(
        "git", "apply", "--numstat", item.fetch("patch"),
        chdir: root
      )
      paths = output.lines.map { |line| line.split("\t").last.chomp }
      expect(status.success?).to be(true)
      expect(paths).to match_array(item.fetch("allowed_files"))
      expect(item.fetch("allowed_files")).to include(
        item.fetch("source")
      )
      expect(item.fetch("spec")).to start_with("spec/acceptance/")
    end
  end
end
