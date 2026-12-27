require_relative "../../spec_helper"

RSpec.describe "process execution results" do
  include ExecutorHarness

  it "reports a missing executable as exit 127" do
    with_executor do
      with_connected_port do |master|
        events = run_request(master, id: "missing-bin",
          executable: "/no/such/alpine-agent-test")
        expect(events).to finish_with(exit_code: 127,
          timed_out: false, request_id: "missing-bin")
      end
    end
  end

  it "preserves a nonzero command exit status" do
    with_executor do
      with_connected_port do |master|
        events = run_request(master, id: "exit-seven",
          executable: "/bin/sh", args: ["-c", "exit 7"])
        expect(events).to finish_with(exit_code: 7,
          timed_out: false, request_id: "exit-seven")
      end
    end
  end
end
