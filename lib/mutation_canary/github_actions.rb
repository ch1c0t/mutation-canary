module MutationCanary
  class GitHubActions
    attr_reader :repository

    def initialize(config, command = Command.new)
      @config = config
      @github = config.github
      @command = command
      @root = config.root
    end

    def authenticate
      %w[git gh].each do |tool|
        raise Error, "Missing command: #{tool}" unless
          @command.executable?(tool)
      end
      if ENV["GITHUB_ACTIONS"] == "true"
        token_name = @github.fetch("token_env", "MUTATION_CANARY_TOKEN")
        token = ENV[token_name]
        raise Error, "Set #{token_name} to a token that can create PRs" if
          token.to_s.empty?
        ENV["GH_TOKEN"] = token
      end
      @command.call("gh", "auth", "status", "--hostname", "github.com",
                    chdir: @root)
      @command.call("gh", "auth", "setup-git", "--hostname", "github.com",
                    chdir: @root)
      @repository = @command.call(
        "gh", "repo", "view", "--json", "nameWithOwner",
        "--jq", ".nameWithOwner", chdir: @root
      ).strip
      raise Error, "Invalid repository name: #{@repository}" unless
        @repository.include?("/")
    end

    def create_pull_request(workspace, mutation)
      title = format(
        @config.pull_request.fetch("title", "[mutation] %{name}"),
        name: mutation.fetch("name")
      )
      body = pull_request_body(workspace, mutation)
      output = @command.call(
        "gh", "pr", "create", "--repo", @repository,
        "--base", workspace.base, "--head", workspace.branch,
        "--title", title, "--body", body, chdir: @root
      )
      url = output.lines.map(&:strip).find do |line|
        line.start_with?("https://github.com/")
      end
      raise Error, "Could not determine created PR URL: #{output}" unless url
      puts "Opened #{url}"
      url
    end

    def wait_for_ci(branch, head_sha)
      timeout = @github.fetch("timeout_seconds", 2400)
      interval = @github.fetch("poll_interval_seconds", 10)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
      loop do
        run = find_run(branch, head_sha)
        return run if run && run["status"] == "completed"
        if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
          raise Error, "Timed out waiting for pull-request CI on #{head_sha}"
        end
        sleep interval
      end
    end

    def details(run_id)
      JSON.parse(@command.call(
        "gh", "run", "view", run_id.to_s, "--repo", @repository,
        "--json", "status,conclusion,jobs,url", chdir: @root
      ))
    end

    def download_report(run_id, directory)
      artifact = @github.fetch("artifact")
      @command.call(
        "gh", "run", "download", run_id.to_s, "--repo", @repository,
        "--name", artifact.fetch("name"), "--dir", directory, chdir: @root
      )
      file = artifact.fetch("file")
      path = Dir.glob(File.join(directory, "**", file)).first
      raise Error, "Report file missing from artifact: #{file}" unless
        path && File.file?(path) && File.size?(path)
      path
    end

    def close_pull_request(url)
      @command.call("gh", "pr", "close", url, "--repo", @repository,
                    "--delete-branch", chdir: @root)
    end

    private

    def pull_request_body(workspace, mutation)
      sections = ["Intentional mutation canary for `#{workspace.branch}`."]
      sections << "Source: `#{mutation["source"]}`" if mutation["source"]
      if mutation["spec"]
        sections << "Targeted acceptance spec: `#{mutation["spec"]}`"
      end
      expected = mutation.fetch("expected_failures").map do |item|
        "- `#{item.fetch("example")}`: `#{item.fetch("assertion")}`"
      end
      sections << (["Expected failures:"] + expected).join("\n")
      sections << "The build must pass. Acceptance must fail on exactly " \
        "these examples and assertions, with no additional failures."
      sections << "This temporary PR is closed after successful verification."
      sections.join("\n\n")
    end

    def find_run(branch, head_sha)
      json = @command.call(
        "gh", "run", "list", "--repo", @repository, "--branch", branch,
        "--event", @github.fetch("event", "pull_request"),
        "--workflow", @github.fetch("workflow"),
        "--json", "databaseId,headSha,status,createdAt", "--limit", "100",
        chdir: @root
      )
      runs = JSON.parse(json)
      runs.select { |run| run["headSha"] == head_sha }
        .max_by { |run| run["createdAt"].to_s }
    rescue JSON::ParserError => error
      raise Error, "Invalid GitHub Actions response: #{error.message}"
    end
  end
end
