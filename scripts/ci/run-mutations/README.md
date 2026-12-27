# Mutation checks

Each mutation is a reviewed unified diff. The runner applies one patch,
rebuilds the C++ executor, and runs its focused acceptance spec.

| Mutation | Source | Focused spec |
| --- | --- | --- |
| Protocol version | `src/protocol.cpp` | `protocol_version_spec.rb` |
| Reserved environment | `src/protocol.cpp` | `environment_spec.rb` |
| Output events | `src/process.cpp` | `streams_spec.rb` |
| Timeout enforcement | `src/process.cpp` | `timeout_spec.rb` |
| Disconnect cleanup | `src/process.cpp` | `interrupt_spec.rb` |

A mutation is detected only when its focused spec fails and the failure
output contains the assertion text declared in `run.sh`.

The runner restores the original source and rebuilds it after every
mutation. An exit trap also attempts restoration after interruption.

Focused RSpec output is retained in `build/mutation-logs/`. CI uploads
these reports as an artifact, including when a mutation check fails.
