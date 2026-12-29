# Mutation patches

Each file introduces one intentionally weakened C++ behavior.
The project manifest, `.mutation-canary.yml`, maps each patch to
its allowed changed file and exact expected acceptance failures.

Run a patch by its manifest name with the standalone
`mutation-canary` command. The runner applies it in a disposable
Git worktree, verifies that no other files changed, and opens a
temporary pull request for the normal CI workflow.

See [check_mutation_pr.md](../check_mutation_pr.md) for usage.
