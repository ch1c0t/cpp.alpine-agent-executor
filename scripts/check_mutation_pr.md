# Mutation pull-request canary

Run one mutation at a time:

```sh
scripts/check_mutation_pr --list
scripts/check_mutation_pr protocol-version
scripts/check_mutation_pr protocol-version test/acceptance-hardening
```

The base branch is optional and defaults to `main`. Passing an explicit
base branch is useful when testing a workflow or spec change before it
reaches `main`.

Each invocation opens exactly one temporary pull request for the
selected mutation. It waits for the pull-request CI and requires:

- `build / build` to pass.
- `acceptance / rspec` to fail.
- The uploaded RSpec JSON report to contain exactly the expected set
  of failed examples and assertions.
- No additional failed examples or errors outside examples.

A mutation may affect more than one acceptance example. The expected
failure set is declared explicitly for each mutation, so both missing
and unexpected failures make verification fail.

The build workflow also verifies the acceptance spec file limits.
The selected mutation patch is checked when the temporary worktree is
prepared; no separate lint workflow is needed.

A verified PR is closed and its remote branch deleted. Unexpected
results leave the PR open for inspection by default. Set
`MUTATION_KEEP_FAILED_PR=0` to close unexpected PRs as well.

The runner requires Ruby 4.1, Git, and GitHub CLI (`gh`). Authenticate
with `gh auth login`, or set `MUTATION_PR_TOKEN`. The token needs
Contents write, Pull requests write, and Actions read permissions.
When running in GitHub Actions, provide a PAT or GitHub App token as
`MUTATION_PR_TOKEN`; the default `GITHUB_TOKEN` makes resulting PR
workflows approval-required.

The check wait defaults to 40 minutes. Change it with
`MUTATION_WAIT_SECONDS`. Downloaded RSpec reports are saved in
`build/mutation-pr-logs/`.

## Mutation cases

| Name | Source | Acceptance spec |
| --- | --- | --- |
| `protocol-version` | `src/protocol.cpp` | `protocol_version_spec.rb` |
| `reserved-environment` | `src/protocol.cpp` | `environment_spec.rb` |
| `output-events` | `src/process.cpp` | `streams_spec.rb` |
| `timeout-enforcement` | `src/process.cpp` | `timeout_spec.rb` |
| `disconnect-process-group` | `src/process.cpp` | `interrupt_spec.rb` |
