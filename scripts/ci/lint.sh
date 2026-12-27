#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

scripts/ci/check-spec-limits.sh
bash -n scripts/ci/run-mutations.sh
bash -n scripts/ci/run-mutations/run-prs.sh
cmake -S . -B build-lint -DCMAKE_BUILD_TYPE=Release
cmake --build build-lint --parallel
