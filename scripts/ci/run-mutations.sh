#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

CURRENT_FILE=""
BACKUP=""
restore() {
  if [[ -n "$CURRENT_FILE" && -f "$BACKUP" ]]; then
    cp "$BACKUP" "$CURRENT_FILE"
    cmake --build build --parallel
    rm -f "$BACKUP"
    CURRENT_FILE=""
    BACKUP=""
  fi
}
trap restore EXIT

mutate() {
  local file="$1" kind="$2" spec="$3" expected="$4"
  local log
  CURRENT_FILE="$file"
  BACKUP="$(mktemp)"
  cp "$file" "$BACKUP"
  python3 - "$file" "$kind" <<'PY'
import pathlib
import sys

path = pathlib.Path(sys.argv[1])
kind = sys.argv[2]
source = path.read_text()
changes = {
    "protocol": [(
        "if (r.protocol != 1)",
        "if (false && r.protocol != 1)")],
    "environment": [("reserved_env(key)", "false")],
    "output": [(
        'port.write_all(event.dump() + "\\n");',
        "(void)event;")],
    "timeout": [(
        "if (!child_done && !timed_out &&",
        "if (false && !timed_out &&")],
    "disconnect": [(
        "auto interrupted = [&] {\n"
        "    kill_and_wait(pid);\n"
        "    child_done = true;",
        "auto interrupted = [&] {\n"
        "    ::kill(pid, SIGKILL);\n"
        "    while (::waitpid(pid, &status, 0) < 0 && errno == EINTR) {}\n"
        "    child_done = true;")],
}
for old, new in changes[kind]:
    if source.count(old) != 1:
        raise SystemExit(f"mutation {kind}: expected one match")
    source = source.replace(old, new, 1)
path.write_text(source)
PY
  cmake --build build --parallel
  install -m 0755 build/alpine-agent-executor dist/mutant
  log="$(mktemp)"
  if bash scripts/ci/run-acceptance.sh dist/mutant "$spec" >"$log" 2>&1; then
    cat "$log"
    echo "mutation survived: $kind" >&2
    rm -f "$log"
    restore
    exit 1
  fi
  if ! grep -Fq "$expected" "$log"; then
    cat "$log"
    echo "mutation caused an unrelated failure: $kind" >&2
    rm -f "$log"
    restore
    exit 1
  fi
  echo "Mutation detected: $kind"
  rm -f "$log"
  restore
}

bash scripts/ci/install-deps.sh
bash scripts/ci/build.sh
mutate src/protocol.cpp protocol \
  spec/acceptance/execution/protocol_version_spec.rb \
  "expected rejected request"
mutate src/protocol.cpp environment \
  spec/acceptance/execution/environment_spec.rb \
  "expected rejected request"
mutate src/process.cpp output \
  spec/acceptance/execution/streams_spec.rb \
  "expected stdout output"
mutate src/process.cpp timeout \
  spec/acceptance/execution/timeout_spec.rb \
  "expected one completion exit=124"
mutate src/process.cpp disconnect \
  spec/acceptance/hotplug/interrupt_spec.rb \
  "disconnect left a descendant process alive"
