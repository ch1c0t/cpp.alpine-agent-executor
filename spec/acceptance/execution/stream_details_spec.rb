require_relative "../../spec_helper"

RSpec.describe "output stream integrity" do
  include ExecutorHarness

  it "captures stderr separately" do
    with_executor do
      with_connected_port do |master|
        events = run_request(master, id: "stderr-check",
          executable: "/bin/sh",
          args: ["-c", "printf diagnostic >&2"])
        expect(events).to emit_output(
          stream: "stderr", data: "diagnostic",
          request_id: "stderr-check")
        expect(events).to finish_with(exit_code: 0)
      end
    end
  end

  it "streams output larger than one read buffer" do
    with_executor do
      with_connected_port do |master|
        events = run_request(master, id: "large-output",
          executable: "/usr/bin/head",
          args: ["-c", "20000", "/dev/zero"])
        expect(events).to emit_output(
          stream: "stdout", data: "\0" * 20000,
          request_id: "large-output")
        expect(events).to finish_with(exit_code: 0)
      end
    end
  end
end
