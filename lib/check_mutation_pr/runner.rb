require "fileutils"
require "json"

module CheckMutationPR
  class Runner
    def initialize(name, base)
      @name = name
      @mutation = MUTATIONS.fetch(name)
      @base = base
      @command = Command.new
      @github = GitHub.new(@command)
      @wait_seconds = wait_seconds
      @log_dir = File.join(ROOT, "build", "mutation-pr-logs")
      @verified = false
    end

    def run
      @github.authenticate
      @workspace = GitWorkspace.new(
        @name, @base, @mutation, @github.repo, @command
      )
      @workspace.prepare
      @workspace.push
      @pull_request = @github.create_pull_request(@workspace, @mutation)
      verify_checks
      @verified = true
      puts "PASS: #{@name} was detected by the expected PR checks."
    ensure
      cleanup
    end

    private

    def wait_seconds
      value = Integer(ENV.fetch("MUTATION_WAIT_SECONDS", "2400"), 10)
      raise Error, "MUTATION_WAIT_SECONDS must be positive" unless value.positive?
      value
    rescue ArgumentError
      raise Error, "MUTATION_WAIT_SECONDS must be a positive integer"
    end

    def verify_checks
      ci_run = @github.wait_for_ci(
        @workspace.branch, @workspace.head_sha, @wait_seconds
      )
      ci = @github.details(ci_run)
      acceptance = find_job(ci, "acceptance / rspec")
      results = {
        "build / build" => job_conclusion(ci, "build / build"),
        "acceptance / rspec" => acceptance ? acceptance["conclusion"] : "missing"
      }
      expected = {
        "build / build" => "success",
        "acceptance / rspec" => "failure"
      }
      raise Error, "Unexpected PR checks: #{results.inspect}" unless results == expected

      verify_failure_log(
        ci_run.fetch("databaseId"), acceptance.fetch("databaseId")
      )
      puts "Build: success; acceptance: expected failure"
      puts "CI: #{ci.fetch('url')}"
    end

    def job_conclusion(run, name)
      job = find_job(run, name)
      job ? job["conclusion"] : "missing"
    end

    def find_job(run, name)
      run.fetch("jobs").find { |item| item["name"] == name }
    end

    def verify_failure_log(run_id, job_id)
      FileUtils.mkdir_p(@log_dir)
      path = File.join(@log_dir, "#{run_tag}-#{@name}.log")
      output = @github.failure_log(run_id, job_id)
      raise Error, "GitHub returned an empty acceptance failure log" \
        if output.strip.empty?
      File.write(path, output)
      expected = [@mutation[:example], @mutation[:assertion]]
      missing = expected.reject { |text| output.include?(text) }
      unless missing.empty?
        raise Error, "Expected failure details absent: " \
          "#{missing.join(', ')}; inspect #{path}"
      end

      puts "Failure log: #{path}"
    end

    def run_tag
      @workspace.branch.split("/")[1]
    end

    def cleanup
      return unless @workspace

      if @pull_request
        if @verified || ENV.fetch("MUTATION_KEEP_FAILED_PR", "1") == "0"
          begin
            @github.close_pull_request(@pull_request)
            @workspace.remote_deleted
          rescue Error => error
            warn "Could not close #{@pull_request}: #{error.message}"
          end
        else
          warn "Leaving unexpected mutation PR open: #{@pull_request}"
        end
      end
      @workspace.cleanup(delete_remote: @pull_request.nil?)
    end
  end
end
