require_relative "../../spec_helper"

RSpec.describe "required request fields" do
  include ExecutorHarness

  it "rejects a request missing its executable" do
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
