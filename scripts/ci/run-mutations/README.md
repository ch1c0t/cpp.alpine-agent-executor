# Pull-request mutation checks

The runner creates one real pull request per intentional source mutation.
It targets the supplied base branch, so that branch must contain the
acceptance specs and workflows being tested.

Run from a checkout of this repository:

```sh
scripts/ci/run-mutations.sh test/acceptance-hardening
```

The runner requires Git, GitHub CLI (`gh`), and `jq`. Authenticate
with `gh auth login`, or provide `MUTATION_PR_TOKEN`.

The token needs repository Contents read/write, Pull requests
read/write, and Actions read permissions. Do not use the default
`GITHUB_TOKEN`: PR workflows created through that token require approval
before checks run. In Actions, provide a PAT or GitHub App token as the
`MUTATION_PR_TOKEN` secret.

For every mutation, the runner creates and pushes a temporary branch,
opens a pull request, and waits for the real `pull_request` workflows.
It requires:

- `build / build` to pass.
- `acceptance / rspec` to fail.
- `cpp` (lint) to pass.
- The failed acceptance log to contain the expected assertion.

| Mutation | Focused spec | Expected assertion |
| --- | --- | --- |
| Protocol version | `protocol_version_spec.rb` | rejected request |
| Reserved environment | `environment_spec.rb` | rejected request |
| Output events | `streams_spec.rb` | stdout output |
| Timeout enforcement | `timeout_spec.rb` | completion exit=124 |
| Disconnect cleanup | `interrupt_spec.rb` | descendant process alive |

PRs that fail in the expected way are closed and their branches deleted.
An unexpected result leaves its PR open for inspection by default.
Set `MUTATION_KEEP_FAILED_PR=0` to clean up unexpected PRs too.

GitHub Actions logs are saved locally in `build/mutation-pr-logs/`.
The check wait defaults to 40 minutes and can be changed with
`MUTATION_WAIT_SECONDS`.
