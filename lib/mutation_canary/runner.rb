module MutationCanary
  class Runner
    def initialize(config, command = Command.new)
      @config = config
      @command = command
      @verified = false
    end

    def run(name, base: nil)
      mutation = @config.mutation(name)
      raise Error, "Unknown mutation: #{name}" unless mutation
      github = GitHubActions.new(@config, @command)
      github.authenticate
      @workspace = GitWorkspace.new(
        @config, mutation,
        base || @config.pull_request.fetch("base", "main"), @command
      )
      @workspace.prepare
      @workspace.push
      @pull_request = github.create_pull_request(@workspace, mutation)
      run = github.wait_for_ci(@workspace.branch, @workspace.head_sha)
      details = github.details(run.fetch("databaseId"))
      verify_checks(details)
      report_path = github.download_report(
        run.fetch("databaseId"), report_directory
      )
      RSpecJSONReport.new(
        report_path, mutation.fetch("expected_failures")
      ).verify!
      @verified = true
      puts "RSpec report: #{report_path}"
      puts "Build: success; acceptance: expected failure"
      puts "CI: #{details["url"]}"
      puts "PASS: #{name} was detected by the expected PR checks."
      true
    ensure
      cleanup(github) if defined?(github) && github
    end

    private

    def verify_checks(details)
      overall = @config.github["overall_conclusion"]
      if overall && details["conclusion"] != overall
        raise Error, "Workflow conclusion was #{details["conclusion"]}; expected #{overall}"
      end
      jobs = details.fetch("jobs")
      expected = @config.github.fetch("jobs")
      actual = expected.each_with_object({}) do |(name, _value), result|
        job = jobs.find { |item| item["name"] == name }
        result[name] = job ? job["conclusion"] : "missing"
      end
      return if actual == expected
      raise Error, "Unexpected PR job conclusions: #{actual.inspect}; expected #{expected.inspect}"
    end

    def report_directory
      path = File.join(
        @config.root, "build", "mutation-canary", @workspace.run_tag
      )
      FileUtils.mkdir_p(path)
      path
    end

    def cleanup(github)
      return unless @workspace
      keep = @config.pull_request.fetch("keep_unexpected", true)
      if @pull_request
        if @verified || !keep
          begin
            github.close_pull_request(@pull_request)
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
