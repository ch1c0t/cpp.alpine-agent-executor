require_relative "../../spec_helper"

RSpec.describe "environment validation" do
  include ExecutorHarness

  %w[LD_PRELOAD LD_LIBRARY_PATH PATH IFS ENV BASH_ENV].each do |key|
    it "rejects #{key} overrides" do
      with_executor do
        with_connected_port do |master|
          send_request(master, {
            protocol: 1, request_id: "unsafe-env",
            executable: "/bin/true", env: {key => "blocked"}
          })
          expect(read_event(master)).to reject_request(
            detail: "environment", request_id: "unsafe-env")
          expect(Dir.children(@runs)).to be_empty
        end
      end
    end
  end

  it "passes allowed environment variables to commands" do
    with_executor do
      with_connected_port do |master|
        events = run_request(master, id: "safe-env",
          executable: "/bin/sh",
          args: ["-c", "printf '%s\\n' \"$AGENT_TEST\""],
          env: {"AGENT_TEST" => "allowed"})
        expect(events).to emit_output(
          stream: "stdout", data: "allowed\n", request_id: "safe-env")
        expect(events).to finish_with(exit_code: 0)
      end
    end
  end
end
