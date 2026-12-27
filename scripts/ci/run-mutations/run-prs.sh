#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
PATCH_DIR="$SCRIPT_DIR"
BASE_BRANCH="${1:-${MUTATION_BASE_BRANCH:-}}"

if [[ -z "$BASE_BRANCH" ]]; then
  echo "Usage: scripts/ci/run-mutations.sh BASE_BRANCH" >&2
  exit 2
fi
if ! git check-ref-format --branch "$BASE_BRANCH" >/dev/null 2>&1; then
  echo "Invalid base branch: $BASE_BRANCH" >&2
  exit 2
fi
if [[ "${GITHUB_ACTIONS:-}" == "true" &&
      -z "${MUTATION_PR_TOKEN:-}" ]]; then
  echo "Set MUTATION_PR_TOKEN; GITHUB_TOKEN leaves PR checks awaiting approval." >&2
  exit 2
fi
if [[ -n "${MUTATION_PR_TOKEN:-}" ]]; then
  export GH_TOKEN="$MUTATION_PR_TOKEN"
fi

for command in git gh jq; do
  command -v "$command" >/dev/null || {
    echo "Missing required command: $command" >&2
    exit 2
  }
done

cd "$ROOT"
gh auth status --hostname github.com
gh auth setup-git --hostname github.com
REPO="${GITHUB_REPOSITORY:-$(gh repo view --json nameWithOwner --jq .nameWithOwner)}"
gh repo view "$REPO" --json nameWithOwner >/dev/null
git remote set-url origin "https://github.com/$REPO.git"
git fetch --no-tags origin "refs/heads/$BASE_BRANCH"
BASE_SHA="$(git rev-parse FETCH_HEAD)"
for workflow in .github/workflows/ci.yml .github/workflows/lint.yml; do
  if ! git cat-file -e "$BASE_SHA:$workflow" 2>/dev/null; then
    echo "Base branch is missing $workflow." >&2
    exit 2
  fi
done

RUN_TAG="${MUTATION_RUN_ID:-$(date -u +%Y%m%dT%H%M%SZ)-$$}"
RUN_TAG="${RUN_TAG//[^A-Za-z0-9._-]/-}"
WAIT_SECONDS="${MUTATION_WAIT_SECONDS:-2400}"
if [[ ! "$WAIT_SECONDS" =~ ^[0-9]+$ ]]; then
  echo "MUTATION_WAIT_SECONDS must be an integer." >&2
  exit 2
fi
LOG_DIR="${MUTATION_LOG_DIR:-$ROOT/build/mutation-pr-logs}"
mkdir -p "$LOG_DIR"

ACTIVE_WORKTREE=""
ACTIVE_BRANCH=""
ACTIVE_REMOTE_BRANCH=""
ACTIVE_PR=""

cleanup() {
  local status=$?
  trap - EXIT

  if [[ -n "$ACTIVE_PR" ]]; then
    if [[ "$status" -eq 0 ||
          "${MUTATION_KEEP_FAILED_PR:-1}" != "1" ]]; then
      gh pr close "$ACTIVE_PR" --repo "$REPO" \
        --delete-branch >/dev/null || status=1
    else
      echo "Leaving unexpected mutation PR open: $ACTIVE_PR"
    fi
  elif [[ -n "$ACTIVE_REMOTE_BRANCH" ]]; then
    git push origin --delete "$ACTIVE_REMOTE_BRANCH" >/dev/null || true
  fi

  if [[ -n "$ACTIVE_WORKTREE" ]]; then
    git worktree remove --force "$ACTIVE_WORKTREE" >/dev/null || true
  fi
  if [[ -n "$ACTIVE_BRANCH" ]]; then
    git branch -D "$ACTIVE_BRANCH" >/dev/null 2>&1 || true
  fi
  exit "$status"
}
trap cleanup EXIT

wait_for_pr_workflows() {
  local branch="$1" head_sha="$2"
  local deadline=$((SECONDS + WAIT_SECONDS))
  local ci_json lint_json ci_run lint_run
  local ci_status lint_status

  while (( SECONDS < deadline )); do
    ci_json="$(gh run list --repo "$REPO" --branch "$branch" \
      --event pull_request --workflow ci.yml \
      --json databaseId,headSha,status,createdAt --limit 10)"
    lint_json="$(gh run list --repo "$REPO" --branch "$branch" \
      --event pull_request --workflow lint.yml \
      --json databaseId,headSha,status,createdAt --limit 10)"

    ci_run="$(jq -c --arg sha "$head_sha" \
      '[.[] | select(.headSha == $sha)] | sort_by(.createdAt) | last // empty' \
      <<<"$ci_json")"
    lint_run="$(jq -c --arg sha "$head_sha" \
      '[.[] | select(.headSha == $sha)] | sort_by(.createdAt) | last // empty' \
      <<<"$lint_json")"

    if [[ -n "$ci_run" && -n "$lint_run" ]]; then
      ci_status="$(jq -r '.status' <<<"$ci_run")"
      lint_status="$(jq -r '.status' <<<"$lint_run")"
      if [[ "$ci_status" == "completed" &&
            "$lint_status" == "completed" ]]; then
        CI_RUN_ID="$(jq -r '.databaseId' <<<"$ci_run")"
        LINT_RUN_ID="$(jq -r '.databaseId' <<<"$lint_run")"
        return 0
      fi
    fi
    sleep 10
  done

  echo "Timed out waiting for pull-request workflows." >&2
  return 1
}

job_conclusion() {
  local json="$1" name="$2"
  jq -r --arg name "$name" \
    '[.jobs[] | select(.name == $name)] |
     if length == 0 then "missing"
     else .[-1].conclusion end' <<<"$json"
}

run_mutation_pr() {
  local name="$1" source="$2" patch="$3" spec="$4"
  local expected="$5" branch worktree head_sha pr_body
  local ci_json lint_json build_result spec_result lint_result
  local log="$LOG_DIR/$RUN_TAG-$name.log"

  branch="mutation-canary/$RUN_TAG/$name"
  worktree="$(mktemp -d "${TMPDIR:-/tmp}/mutation-$name.XXXXXX")"
  rmdir "$worktree"

  echo
  echo "=== Pull-request mutation: $name ==="
  echo "Base: $BASE_BRANCH ($BASE_SHA)"
  echo "Source: $source"
  echo "Spec: $spec"

  git worktree add -b "$branch" "$worktree" "$BASE_SHA"
  ACTIVE_WORKTREE="$worktree"
  ACTIVE_BRANCH="$branch"
  ACTIVE_REMOTE_BRANCH="$branch"
  if ! git -C "$worktree" cat-file -e "HEAD:$spec" 2>/dev/null; then
    echo "Base branch is missing focused spec: $spec" >&2
    return 1
  fi

  git -C "$worktree" apply --check "$PATCH_DIR/$patch"
  git -C "$worktree" apply "$PATCH_DIR/$patch"

  local changed
  changed="$(git -C "$worktree" diff --name-only)"
  if [[ "$changed" != "$source" ]]; then
    echo "Mutation changed unexpected files: $changed" >&2
    return 1
  fi

  git -C "$worktree" config user.name "github-actions[bot]"
  git -C "$worktree" config user.email \
    "41898282+github-actions[bot]@users.noreply.github.com"
  git -C "$worktree" add -- "$source"
  git -C "$worktree" commit -m "test: introduce $name mutation"
  head_sha="$(git -C "$worktree" rev-parse HEAD)"
  git -C "$worktree" push --set-upstream origin "$branch"

  pr_body="Intentional mutation canary. This PR weakens $name in
$source.

Expected focused spec: $spec
Expected assertion: $expected

The acceptance check must fail on that assertion. Build and lint
checks must pass. This PR is automatically closed after verification."
  ACTIVE_PR="$(gh pr create --repo "$REPO" --base "$BASE_BRANCH" \
    --head "$branch" --title "[mutation] $name" --body "$pr_body")"
  echo "Opened: $ACTIVE_PR"

  wait_for_pr_workflows "$branch" "$head_sha"

  ci_json="$(gh run view "$CI_RUN_ID" --repo "$REPO" \
    --json status,conclusion,jobs)"
  lint_json="$(gh run view "$LINT_RUN_ID" --repo "$REPO" \
    --json status,conclusion,jobs)"

  build_result="$(job_conclusion "$ci_json" "build / build")"
  spec_result="$(job_conclusion "$ci_json" "acceptance / rspec")"
  lint_result="$(job_conclusion "$lint_json" "cpp")"

  if [[ "$build_result" != "success" ]]; then
    echo "Build check was $build_result, expected success." >&2
    return 1
  fi
  if [[ "$spec_result" != "failure" ]]; then
    echo "Acceptance check was $spec_result, expected failure." >&2
    return 1
  fi
  if [[ "$lint_result" != "success" ]]; then
    echo "Lint check was $lint_result, expected success." >&2
    return 1
  fi

  gh run view "$CI_RUN_ID" --repo "$REPO" --log-failed >"$log" || true
  if ! grep -Fq -- "$expected" "$log"; then
    cat "$log"
    echo "Acceptance failed without expected assertion: $name" >&2
    return 1
  fi

  echo "PASS: PR acceptance failed on the intended assertion."
  echo "Build: $build_result; acceptance: $spec_result; lint: $lint_result"
  echo "CI run: $(gh run view "$CI_RUN_ID" --repo "$REPO" --json url --jq .url)"
  echo "Lint run: $(gh run view "$LINT_RUN_ID" --repo "$REPO" --json url --jq .url)"
  echo "Failure log: $log"

  gh pr close "$ACTIVE_PR" --repo "$REPO" --delete-branch
  ACTIVE_PR=""
  ACTIVE_REMOTE_BRANCH=""
  git worktree remove --force "$ACTIVE_WORKTREE"
  ACTIVE_WORKTREE=""
  git branch -D "$ACTIVE_BRANCH" >/dev/null
  ACTIVE_BRANCH=""
}

run_mutation_pr protocol-version src/protocol.cpp \
  protocol-version.patch spec/acceptance/execution/protocol_version_spec.rb \
  "expected rejected request"
run_mutation_pr reserved-environment src/protocol.cpp \
  reserved-environment.patch spec/acceptance/execution/environment_spec.rb \
  "expected rejected request"
run_mutation_pr output-events src/process.cpp \
  output-events.patch spec/acceptance/execution/streams_spec.rb \
  "expected stdout output"
run_mutation_pr timeout-enforcement src/process.cpp \
  timeout-enforcement.patch spec/acceptance/execution/timeout_spec.rb \
  "expected one completion exit=124"
run_mutation_pr disconnect-process-group src/process.cpp \
  disconnect-process-group.patch \
  spec/acceptance/hotplug/interrupt_spec.rb \
  "disconnect left a descendant process alive"

echo
echo "All five real pull-request mutation checks passed."
