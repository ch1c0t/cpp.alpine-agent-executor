# Mutation pull-request canaries

This repository uses the standalone
[mutation-canary](https://github.com/ch1c0t/mutation-canary) CLI.
Install it on `$PATH` using the
[upstream instructions](https://github.com/ch1c0t/mutation-canary#install-the-command-on-path).

Run one mutation at a time:

~~~sh
mutation-canary --list
mutation-canary protocol-version
mutation-canary --base test/acceptance-hardening protocol-version
~~~

The project-specific manifest is `.mutation-canary.yml`. It declares
the patch, exact allowed source files, GitHub Actions workflow and job
conclusions, report artifact, and complete expected RSpec failure set.

The canary requires:

- `build / build` to succeed.
- `acceptance / rspec` to fail.
- The uploaded `rspec-report.json` to contain exactly the expected
  failed examples and assertion messages.
- No errors outside examples or unexpected failures.

The acceptance workflow already uploads the RSpec JSON report with
`if: always()`, so failed acceptance examples remain inspectable.
Mutation PRs are excluded from the push trigger to avoid duplicate
runs; their pull-request workflow still executes.

A verified PR is closed and its remote branch deleted. Unexpected
results remain open by default. Change
`pull_request.keep_unexpected` in the manifest to close them as well.

Downloaded reports are stored under `build/mutation-canary/`.
The former `scripts/check_mutation_pr` entrypoint remains as a small
compatibility wrapper; use the standalone command directly.
