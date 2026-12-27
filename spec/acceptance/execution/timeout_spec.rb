require_relative "../../spec_helper"

RSpec.describe "command timeout" do
  include ExecutorHarness

  it "terminates the process group after its deadline" do
    with_executor do
      with_connected_port do |master|
        events = run_request(master, id: "timeout-001",
          executable: "/bin/sh",
          args: ["-c", "sleep 5 & echo $!; wait"], timeout_ms: 200)
        expect(events).to finish_with(exit_code: 124,
          timed_out: true, request_id: "timeout-001")
        output = events.select { |e| e["type"] == "output" }
          .map { |e| Base64.decode64(e["data_base64"]) }.join
        child = Integer(output)
        expect { Process.kill(0, child) }.to raise_error(Errno::ESRCH)
        expect(audit_events).to record_audit_sequence(
          "command_accepted", "process_started",
          "process_timed_out", "command_finished",
          request_id: "timeout-001")
      end
    end
  end
end
