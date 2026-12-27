module CheckMutationPR
  MUTATIONS = {
    "protocol-version" => {
      source: "src/protocol.cpp",
      patch: "protocol-version.patch",
      spec: "spec/acceptance/execution/protocol_version_spec.rb",
      example: "rejects unsupported protocol versions",
      assertion: "expected rejected request"
    },
    "reserved-environment" => {
      source: "src/protocol.cpp",
      patch: "reserved-environment.patch",
      spec: "spec/acceptance/execution/environment_spec.rb",
      example: "rejects LD_PRELOAD overrides",
      assertion: "expected rejected request"
    },
    "output-events" => {
      source: "src/process.cpp",
      patch: "output-events.patch",
      spec: "spec/acceptance/execution/streams_spec.rb",
      example: "streams output and records completion",
      assertion: "expected stdout output"
    },
    "timeout-enforcement" => {
      source: "src/process.cpp",
      patch: "timeout-enforcement.patch",
      spec: "spec/acceptance/execution/timeout_spec.rb",
      example: "terminates the process group after its deadline",
      assertion: "expected one completion exit=124"
    },
    "disconnect-process-group" => {
      source: "src/process.cpp",
      patch: "disconnect-process-group.patch",
      spec: "spec/acceptance/hotplug/interrupt_spec.rb",
      example: "kills a running command and accepts a replacement",
      assertion: "disconnect left a descendant process alive"
    }
  }.transform_values(&:freeze).freeze
end
