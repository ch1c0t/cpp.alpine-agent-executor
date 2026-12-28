#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
BINARY="${1:?usage: run-acceptance.sh EXECUTABLE [SPEC]}"
SPEC="${2:-spec}"
REPORT="$ROOT/build/rspec-report.json"
mkdir -p "$(dirname "$REPORT")"
rm -f "$REPORT"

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
bundle exec rspec --format progress --format json \
  --out "$REPORT" "$SPEC"

if [[ "$SPEC" == "spec" ]]; then
  ruby -rjson -e '
    count = JSON.parse(File.read(ARGV.fetch(0)))
      .fetch("summary").fetch("example_count")
    minimum = Integer(ENV.fetch("SPEC_MIN_EXAMPLES", "24"))
    abort "only #{count} examples discovered; need #{minimum}" \
      if count < minimum
    puts "Verified #{count} acceptance examples."
  ' "$REPORT"
fi
