require "yaml"

RSpec.describe "RSpec report artifact contract" do
  let(:root) { File.expand_path("..", __dir__) }

  it "names the project report independently" do
    path = File.join(root, ".github/workflows/rspec.yml")
    workflow = File.read(path)
    expect(workflow).to include("name: project.rspec-report")
    expect(workflow).to include("build/project.rspec-report.json")
  end

  it "configures mutation-canary for the acceptance report" do
    path = File.join(root, ".mutation-canary.yml")
    config = YAML.safe_load_file(path)
    artifact = config.fetch("github").fetch("artifact")
    expect(artifact).to include(
      "name" => "acceptance.rspec-report",
      "file" => "acceptance.rspec-report.json"
    )
  end
end
