# Mutation patches

Each file is one intentionally weakened C++ behavior. The Ruby
`scripts/check_mutation_pr` runner selects exactly one patch, opens a
temporary pull request, and verifies the corresponding GitHub checks.

See [check_mutation_pr.md](../check_mutation_pr.md) for usage.
