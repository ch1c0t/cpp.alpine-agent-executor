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

      verify_acceptance_report(ci_run.fetch("databaseId"))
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

    def verify_acceptance_report(run_id)
      directory = File.join(@log_dir, "#{run_tag}-#{@name}")
      FileUtils.rm_rf(directory)
      FileUtils.mkdir_p(directory)
      @github.download_acceptance_report(run_id, directory)
      path = File.join(directory, "rspec-report.json")
      unless File.file?(path) && File.size(path).positive?
        raise Error, "Missing RSpec JSON report: #{path}"
      end

      report = JSON.parse(File.read(path))
      summary = report.fetch("summary")
      examples = report.fetch("examples")
      failures = examples.select { |item| item["status"] == "failed" }
      expected = expected_failures
      errors = summary.fetch("errors_outside_of_examples_count", 0)
      unless summary.fetch("failure_count") == expected.length &&
             failures.length == expected.length && errors.zero?
        raise Error, "Expected #{expected.length} RSpec failures: " \
          "#{summary.inspect}; inspect #{path}"
      end

      verify_expected_failures(failures, expected, path)
      puts "RSpec report: #{path}"
    rescue JSON::ParserError, KeyError => error
      raise Error, "Invalid RSpec JSON report #{path}: #{error.message}"
    end

    def expected_failures
      @mutation.fetch(:expected_failures) do
        [{example: @mutation[:example], assertion: @mutation[:assertion]}]
      end
    end

    def verify_expected_failures(failures, expected, path)
      remaining = failures.dup
      expected.each do |item|
        index = remaining.index do |failure|
          description = failure.fetch("full_description", "")
          message = failure.dig("exception", "message").to_s
          description.end_with?(item.fetch(:example)) &&
            message.include?(item.fetch(:assertion))
        end
        unless index
          raise Error, "Expected failure absent: #{item.inspect}; inspect #{path}"
        end
        remaining.delete_at(index)
      end
      return if remaining.empty?

      unexpected = remaining.map { |item| item["full_description"] }
      raise Error, "Unexpected RSpec failures: #{unexpected.inspect}; inspect #{path}"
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
