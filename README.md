# cpp.alpine-agent-executor

A C++23 command executor for Alpine guests, controlled by a host over a
dedicated QEMU virtio-serial port. This is a native implementation of the
same protocol and runtime behavior as
[ch1c0t/rust.alpine-agent-executor](https://github.com/ch1c0t/rust.alpine-agent-executor).

The service discovers a port by its stable name under
`/sys/class/virtio-ports/*/name`; it does not assume a fixed `vport`
number. It rescans while waiting, treats HUP/ERR/EOF as disconnection,
stops a running process group when the transport disappears, and reopens
the port after hotplug.

## Build

On Debian or Ubuntu:

~~~sh
sudo apt-get install build-essential cmake libssl-dev nlohmann-json3-dev
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build --parallel
~~~

On Alpine:

~~~sh
apk add build-base cmake openssl-dev nlohmann-json
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build --parallel
~~~

The result is `build/alpine-agent-executor`. The project requires a
C++23 compiler and OpenSSL's Crypto library.

## QEMU configuration

Add a dedicated port alongside the existing QEMU Guest Agent port:

~~~sh
-chardev socket,id=agent_exec,path=/run/alpine.agent/exec.sock,server=on,wait=off
-device virtserialport,chardev=agent_exec,name=org.alpine.agent.exec.0
~~~

QEMU owns the host-side listening socket. The executor opens the guest-side
virtio character device. Keep QGA on its existing port. Restrict access to
the host socket and run the executor under an appropriately privileged
guest identity.

## Run in the guest

~~~sh
sudo install -m 0755 build/alpine-agent-executor \
  /usr/sbin/alpine-agent-executor
sudo install -m 0755 packaging/alpine-agent-executor.initd \
  /etc/init.d/alpine-agent-executor
sudo install -m 0644 packaging/alpine-agent-executor.confd \
  /etc/conf.d/alpine-agent-executor
sudo rc-update add alpine-agent-executor default
sudo rc-service alpine-agent-executor start
~~~

The service starts before the device exists and waits for it to appear.
It processes one request at a time. Commands are invoked directly with
`execve` semantics; no shell is inserted implicitly. Timeouts and device
loss terminate the command's process group.

## Protocol and artifacts

Requests and responses are newline-delimited JSON. Output chunks are
base64-encoded. Each command receives a private directory containing
`request.json`, `stdout.bin`, `stderr.bin`, and `result.json`.
The append-only audit log records request acceptance, process lifecycle,
completion, and port connections/disconnections.

See [docs/PROTOCOL.md](docs/PROTOCOL.md) for the wire protocol.

## Acceptance suite

The cross-implementation black-box suite lives in
[ch1c0t/alpine-agent-executor.acceptance](https://github.com/ch1c0t/alpine-agent-executor.acceptance).
CI runs it against the built executable after the C++ build job. It owns
the behavior contract shared with other executor implementations and
uploads the `acceptance.rspec-report` artifact containing
`acceptance.rspec-report.json`. Mutation-canary reads this report.

## Project RSpec suite

The separate reusable workflow in `.github/workflows/rspec.yml` tests
C++-repository contracts without launching the built executable. It checks
CMake source registration and compiler settings, version consistency,
OpenRC packaging paths and defaults, and mutation patch boundaries and
expected outcomes. Its `project.rspec-report` artifact contains
`project.rspec-report.json` and is independent of the acceptance report.

## Mutation PR checks

Mutation canaries use the standalone
[mutation-canary](https://github.com/ch1c0t/mutation-canary) CLI.
Install it on `$PATH` by following its
[installation instructions](https://github.com/ch1c0t/mutation-canary#install-the-command).

From this repository, run one canary at a time:

~~~sh
mutation-canary --list
mutation-canary protocol-version
mutation-canary --base test/acceptance-hardening protocol-version
~~~

The project-specific mutation patches and expected RSpec failure sets live
in [.mutation-canary.yml](.mutation-canary.yml). The CLI creates a temporary
pull request, waits for CI on the exact mutation commit, requires the build
and project RSpec jobs to pass and acceptance to fail on exactly the
declared examples and assertions, then closes a verified PR and deletes
its branch. Unexpected results are left open for inspection by default.

The compatibility command `scripts/check_mutation_pr` forwards to
`mutation-canary` and also accepts the former positional base-branch
argument. The standalone CLI is preferred.

The tool requires Ruby 4.1, Git, and GitHub CLI. Authenticate locally with
`gh auth login`. See
[`scripts/check_mutation_pr.md`](scripts/check_mutation_pr.md) for
the target-project setup and expected CI behavior.
