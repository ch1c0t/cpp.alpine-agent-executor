#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

scripts/ci/check-spec-limits.sh
for source in scripts/check_mutation_pr lib/check_mutation_pr.rb \
  lib/check_mutation_pr/*.rb; do
  ruby -c "$source"
done
scripts/check_mutation_pr --list >/dev/null
for patch in scripts/mutations/*.patch; do
  if ! git apply --check "$patch" 2>/dev/null; then
    git apply --check --reverse "$patch"
  fi
done
cmake -S . -B build-lint -DCMAKE_BUILD_TYPE=Release
cmake --build build-lint --parallel
