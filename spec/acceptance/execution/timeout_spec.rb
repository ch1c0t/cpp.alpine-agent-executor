require_relative "../../spec_helper"

RSpec.describe "command timeout" do
  include ExecutorHarness

  it "terminates the process group after its deadline" do
    with_executor do
      with_connected_port do |master|
        marker = File.join(@directory, "child-finished")
        command = "(sleep 0.6; echo done > #{marker}) & wait; sleep 2"
        events = run_request(master, id: "timeout-001",
          executable: "/bin/sh", args: ["-c", command],
          timeout_ms: 200)
        expect(events).to finish_with(exit_code: 124,
          timed_out: true, request_id: "timeout-001")
        sleep 0.7
        expect(File).not_to exist(marker)
        expect(audit_events).to record_audit_sequence(
          "command_accepted", "process_started",
          "process_timed_out", "command_finished",
          request_id: "timeout-001")
      end
    end
  end
end
