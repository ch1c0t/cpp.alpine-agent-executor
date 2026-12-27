#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

scripts/ci/check-spec-limits.sh
ruby -c scripts/check_mutation_pr
cmake -S . -B build-lint -DCMAKE_BUILD_TYPE=Release
cmake --build build-lint --parallel
