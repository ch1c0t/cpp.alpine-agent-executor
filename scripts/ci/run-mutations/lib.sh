#!/usr/bin/env bash
set -euo pipefail

CURRENT_FILE=""
BACKUP=""
LOG_DIR=""

restore_current() {
  [[ -n "$CURRENT_FILE" ]] || return 0
  local file="$CURRENT_FILE"
  local backup="$BACKUP"
  echo "Restoring original source: $file"
  if ! cp -- "$backup" "$file"; then
    echo "ERROR: could not restore $file" >&2
    return 1
  fi
  if ! cmake --build build --parallel; then
    echo "ERROR: could not rebuild restored source" >&2
    return 1
  fi
  if ! rm -f -- "$backup"; then
    echo "ERROR: could not remove backup $backup" >&2
    return 1
  fi
  CURRENT_FILE=""
  BACKUP=""
}

restore_on_exit() {
  local status=$?
  trap - EXIT
  if ! restore_current; then
    status=1
  fi
  exit "$status"
}

run_mutation() {
  local name="$1" source="$2" patch="$3"
  local spec="$4" expected="$5"
  local log="$LOG_DIR/$name.log"
  local patch_target

  echo
  echo "=== Mutation: $name ==="
  echo "Source: $source"
  echo "Patch:  $patch"
  echo "Spec:   $spec"

  patch_target="$(sed -n 's/^+++ b\///p' "$patch" | head -n 1)"
  if [[ "$patch_target" != "$source" ]]; then
    echo "ERROR: patch target does not match source" >&2
    return 1
  fi

  local backup
  backup="$(mktemp)"
  if ! cp -- "$source" "$backup"; then
    rm -f -- "$backup"
    echo "ERROR: could not back up $source" >&2
    return 1
  fi
  CURRENT_FILE="$source"
  BACKUP="$backup"

  git apply --check "$patch"
  git apply "$patch"
  echo "Applied source diff:"
  git diff --no-ext-diff -- "$source"

  echo "Compiling mutated source..."
  cmake --build build --parallel
  mkdir -p dist
  install -m 0755 build/alpine-agent-executor dist/mutant

  echo "Running focused acceptance spec..."
  if bash scripts/ci/run-acceptance.sh dist/mutant "$spec" \
      >"$log" 2>&1; then
    cat "$log"
    echo "ERROR: mutation survived: $name" >&2
    return 1
  fi

  if ! grep -Fq -- "$expected" "$log"; then
    cat "$log"
    echo "ERROR: unrelated failure for mutation: $name" >&2
    return 1
  fi

  cat "$log"
  echo "PASS: mutation detected ($name)"
  echo "Report: $log"
  restore_current
}
