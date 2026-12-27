module CheckMutationPR
  ROOT = File.expand_path("..", __dir__)
  PATCHES = File.join(ROOT, "scripts", "mutations")

  class Error < StandardError; end
end

require_relative "check_mutation_pr/mutations"
require_relative "check_mutation_pr/command"
require_relative "check_mutation_pr/git_workspace"
require_relative "check_mutation_pr/github"
require_relative "check_mutation_pr/runner"
require_relative "check_mutation_pr/cli"
