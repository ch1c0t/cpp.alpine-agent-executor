require "digest"
require_relative "../../spec_helper"

RSpec.describe "command artifacts" do
  include ExecutorHarness

  it "hashes raw output and omits environment values" do
    with_executor do
      with_connected_port do |master|
        run_request(master, id: "artifact-check",
          executable: "/bin/sh",
          args: ["-c", "printf artifact-output"],
          env: {"AGENT_SECRET" => "secret-value"})
        run = File.join(@runs, Dir.children(@runs).fetch(0))
        result = JSON.parse(File.read(File.join(run, "result.json")))
        manifest = File.read(File.join(run, "request.json"))
        output = File.binread(File.join(run, "stdout.bin"))
        expect(result["stdout_sha256"]).to eq(
          Digest::SHA256.hexdigest(output))
        expect(output).to eq("artifact-output")
        expect(manifest).to include("AGENT_SECRET")
        expect(manifest).not_to include("secret-value")
      end
    end
  end
end
