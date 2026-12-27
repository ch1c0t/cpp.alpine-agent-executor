require_relative "../../spec_helper"

RSpec.describe "JSONL request framing" do
  include ExecutorHarness

  it "accepts a request split across writes" do
    with_executor do
      with_connected_port do |master|
        request = JSON.generate(protocol: 1, request_id: "split",
          executable: "/bin/echo", args: ["fragmented"])
        master.write(request[0, 12])
        expect { read_event(master, timeout: 0.1) }
          .to raise_error(Timeout::Error)
        master.write(request[12..] + "\n")
        expect(read_until_finish(master)).to finish_with(exit_code: 0)
      end
    end
  end

  it "processes multiple frames received in one write" do
    with_executor do
      with_connected_port do |master|
        first = {protocol: 1, request_id: "batch-one",
          executable: "/bin/true"}
        second = {protocol: 1, request_id: "batch-two",
          executable: "/bin/true"}
        master.write(JSON.generate(first) + "\n" +
          JSON.generate(second) + "\n")
        events = 2.times.map { read_until_finish(master) }.flatten
        ids = events.select { |e| e["type"] == "command_finished" }
        expect(ids.map { |e| e["request_id"] }).to eq(
          ["batch-one", "batch-two"])
      end
    end
  end
end
