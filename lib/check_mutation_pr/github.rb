require "json"

module CheckMutationPR
  class GitHub
    def initialize(command)
      @command = command
    end

    attr_reader :repo

    def authenticate
      if ENV["GITHUB_ACTIONS"] == "true" &&
         ENV["MUTATION_PR_TOKEN"].to_s.empty?
        raise Error, "Set MUTATION_PR_TOKEN; GITHUB_TOKEN checks need approval"
      end
      ENV["GH_TOKEN"] = ENV["MUTATION_PR_TOKEN"] if ENV["MUTATION_PR_TOKEN"]
      %w[git gh].each do |tool|
        raise Error, "Missing command: #{tool}" unless @command.executable?(tool)
      end
      @command.call("gh", "auth", "status", "--hostname", "github.com")
      @command.call("gh", "auth", "setup-git", "--hostname", "github.com")
      @repo = ENV["GITHUB_REPOSITORY"].to_s
      @repo = repository_name if @repo.empty?
      raise Error, "Invalid repository name: #{@repo}" unless
        @repo.match?(/\A[^\/]+\/[^\/]+\z/)
    end

    def create_pull_request(workspace, mutation)
      body = <<~BODY
        Intentional mutation canary for `#{workspace.branch}`.

        Source: `#{mutation[:source]}`
        Targeted acceptance spec: `#{mutation[:spec]}`
        Expected failures:
        #{expected_failures(mutation).map { |item|
          "- `#{item[:example]}`: `#{item[:assertion]}`"
        }.join("\n")}

        The build must pass. Acceptance must fail on exactly these
        examples and assertions, with no additional failures.
        This temporary PR is closed after successful verification.
      BODY
      output = @command.call(
        "gh", "pr", "create", "--repo", @repo,
        "--base", workspace_base(workspace),
        "--head", workspace.branch,
        "--title", "[mutation] #{mutation_name(mutation)}",
        "--body", body
      )
      url = output[/https:\/\/github\.com\/[^\s]+/]
      raise Error, "Could not determine created PR URL: #{output}" unless url

      puts "Opened #{url}"
      url
    end

    def close_pull_request(url)
      @command.call("gh", "pr", "close", url, "--repo", @repo,
                    "--delete-branch")
    end

    def wait_for_ci(branch, head_sha, seconds)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + seconds
      loop do
        ci = find_ci_run(branch, head_sha)
        return ci if completed?(ci)

        if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
          raise Error, "Timed out waiting for pull-request CI"
        end
        sleep 10
      end
    end

    def details(run)
      JSON.parse(@command.call(
        "gh", "run", "view", run.fetch("databaseId").to_s,
        "--repo", @repo, "--json", "status,conclusion,jobs,url"
      ))
    end

    def download_acceptance_report(run_id, directory)
      @command.call(
        "gh", "run", "download", run_id.to_s,
        "--repo", @repo, "--name", "rspec-report",
        "--dir", directory
      )
    end

    private

    def expected_failures(mutation)
      mutation.fetch(:expected_failures) do
        [{example: mutation[:example], assertion: mutation[:assertion]}]
      end
    end

    def repository_name
      @command.call("gh", "repo", "view", "--json", "nameWithOwner",
                    "--jq", ".nameWithOwner").strip
    end

    def find_ci_run(branch, head_sha)
      json = @command.call(
        "gh", "run", "list", "--repo", @repo,
        "--branch", branch, "--event", "pull_request",
        "--workflow", "ci.yml",
        "--json", "databaseId,headSha,status,createdAt", "--limit", "20"
      )
      runs = JSON.parse(json)
      runs.select { |run| run["headSha"] == head_sha }
        .max_by { |run| run["createdAt"].to_s }
    end

    def completed?(run)
      run && run["status"] == "completed"
    end

    def workspace_base(workspace)
      workspace.base
    end

    def mutation_name(mutation)
      MUTATIONS.find { |_name, value| value.equal?(mutation) }&.first
    end
  end
end
