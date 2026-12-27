#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
BINARY="${1:?usage: run-acceptance.sh EXECUTABLE}"

case "$BINARY" in
  /*) ;;
  *) BINARY="$ROOT/$BINARY" ;;
esac

if [[ ! -s "$BINARY" ]]; then
  echo "uploaded executable is missing or empty: $BINARY" >&2
  exit 1
fi

chmod +x "$BINARY"
export ALPINE_AGENT_EXECUTOR="$BINARY"

cd "$ROOT"
bundle check
bundle exec rspec --fail-if-no-examples
scripts/ci/check-empty-suite.sh
