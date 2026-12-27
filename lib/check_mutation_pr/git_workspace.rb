require "fileutils"
require "securerandom"
require "tmpdir"

module CheckMutationPR
  class GitWorkspace
    attr_reader :branch, :head_sha, :base_sha, :base, :remote

    def initialize(name, base, mutation, repo, command)
      @name = name
      @base = base
      @mutation = mutation
      @repo = repo
      @command = command
      @remote = "https://github.com/#{repo}.git"
      @branch = "mutation-canary/#{run_tag}/#{name}"
      @pushed = false
    end

    def prepare
      @command.call("git", "check-ref-format", "--branch", @base)
      @command.call("git", "fetch", "--no-tags", @remote,
                    "refs/heads/#{@base}")
      @base_sha = @command.call("git", "rev-parse", "FETCH_HEAD").strip
      verify_base_files
      create_worktree
      apply_mutation
      commit_mutation
    end

    def push
      @command.call("git", "-C", @worktree, "push",
                    "--set-upstream", @remote, @branch)
      @pushed = true
    end

    def cleanup(delete_remote:)
      if delete_remote && @pushed
        @command.optional("git", "push", @remote, "--delete", @branch)
      end
      @command.optional("git", "worktree", "remove", "--force", @worktree) if @worktree
      @command.optional("git", "branch", "-D", @branch) if @local_branch
      FileUtils.remove_entry(@temp_dir) if @temp_dir && File.exist?(@temp_dir)
    end

    def remote_deleted
      @pushed = false
    end

    private

    def run_tag
      ENV.fetch("MUTATION_RUN_ID") do
        "#{Time.now.utc.strftime('%Y%m%dT%H%M%S')}-#{SecureRandom.hex(4)}"
      end.gsub(/[^A-Za-z0-9._-]/, "-")
    end

    def verify_base_files
      paths = [
        ".github/workflows/ci.yml",
        ".github/workflows/lint.yml",
        @mutation[:spec]
      ]
      paths.each do |path|
        @command.call("git", "cat-file", "-e", "#{@base_sha}:#{path}")
      end
    end

    def create_worktree
      @temp_dir = Dir.mktmpdir("mutation-#{@name}-")
      @worktree = File.join(@temp_dir, "worktree")
      @command.call("git", "worktree", "add", "-b", @branch,
                    @worktree, @base_sha)
      @local_branch = true
    end

    def apply_mutation
      patch = File.join(PATCHES, @mutation[:patch])
      @command.call("git", "-C", @worktree, "apply", "--check", patch)
      @command.call("git", "-C", @worktree, "apply", patch)
      changed = @command.call("git", "-C", @worktree,
                              "diff", "--name-only").lines.map(&:strip)
      return if changed == [@mutation[:source]]

      raise Error, "Mutation changed unexpected files: #{changed.inspect}"
    end

    def commit_mutation
      @command.call("git", "-C", @worktree, "add", "--",
                    @mutation[:source])
      @command.call("git", "-C", @worktree,
                    "-c", "user.name=mutation-check",
                    "-c", "user.email=mutation-check@users.noreply.github.com",
                    "commit", "-m", "test: introduce #{@name} mutation")
      @head_sha = @command.call(
        "git", "-C", @worktree, "rev-parse", "HEAD"
      ).strip
    end
  end
end
