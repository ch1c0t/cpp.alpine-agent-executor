#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
cd "$ROOT"

source "$SCRIPT_DIR/lib.sh"
LOG_DIR="${MUTATION_LOG_DIR:-$ROOT/build/mutation-logs}"
mkdir -p "$LOG_DIR"

trap restore_on_exit EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

bash scripts/ci/install-deps.sh
bash scripts/ci/build.sh

run_mutation protocol-version src/protocol.cpp \
  "$SCRIPT_DIR/protocol-version.patch" \
  spec/acceptance/execution/protocol_version_spec.rb \
  "expected rejected request"

run_mutation reserved-environment src/protocol.cpp \
  "$SCRIPT_DIR/reserved-environment.patch" \
  spec/acceptance/execution/environment_spec.rb \
  "expected rejected request"

run_mutation output-events src/process.cpp \
  "$SCRIPT_DIR/output-events.patch" \
  spec/acceptance/execution/streams_spec.rb \
  "expected stdout output"

run_mutation timeout-enforcement src/process.cpp \
  "$SCRIPT_DIR/timeout-enforcement.patch" \
  spec/acceptance/execution/timeout_spec.rb \
  "expected one completion exit=124"

run_mutation disconnect-process-group src/process.cpp \
  "$SCRIPT_DIR/disconnect-process-group.patch" \
  spec/acceptance/hotplug/interrupt_spec.rb \
  "disconnect left a descendant process alive"

echo
echo "All mutations were detected."
echo "Reports: $LOG_DIR"
