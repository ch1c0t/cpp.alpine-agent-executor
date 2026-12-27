require_relative "../../spec_helper"

RSpec.describe "invalid protocol frames" do
  include ExecutorHarness

  it "rejects malformed JSON without creating a run" do
    with_executor do
      with_connected_port do |master|
        master.write("{broken}\n")
        expect(read_event(master)).to include("type" => "request_rejected")
        expect(Dir.children(@runs)).to be_empty
      end
    end
  end

  it "rejects unknown fields before execution" do
    with_executor do
      with_connected_port do |master|
        send_request(master, {protocol: 1, request_id: "unknown",
          executable: "/bin/true", unexpected: true})
        expect(read_event(master)).to reject_request(
          detail: "unknown field", request_id: "unknown")
        expect(Dir.children(@runs)).to be_empty
      end
    end
  end

  it "rejects requests missing required fields" do
    with_executor do
      with_connected_port do |master|
        send_request(master, {protocol: 1, request_id: "missing"})
        expect(read_event(master)).to reject_request(
          detail: "missing field: executable")
        expect(Dir.children(@runs)).to be_empty
      end
    end
  end
end
