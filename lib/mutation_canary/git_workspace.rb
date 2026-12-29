module MutationCanary
  class GitWorkspace
    attr_reader :branch, :head_sha, :base, :run_tag

    def initialize(config, mutation, base, command = Command.new)
      @config = config
      @mutation = mutation
      @base = base
      @command = command
      @root = config.root
      @remote = config.git.fetch("remote", "origin")
      stamp = Time.now.utc.strftime("%Y%m%dT%H%M%S")
      @run_tag = "#{stamp}-#{SecureRandom.hex(4)}"
      @branch = [
        config.pull_request.fetch("branch_prefix", "mutation-canary"),
        @run_tag,
        mutation.fetch("name")
      ].join("/")
      @pushed = false
    end

    def prepare
      @command.call("git", "check-ref-format", "--branch", @base,
                    chdir: @root)
      @command.call("git", "fetch", "--no-tags", @remote,
                    "refs/heads/#{@base}", chdir: @root)
      @base_sha = @command.call("git", "rev-parse", "FETCH_HEAD",
                                chdir: @root).strip
      create_worktree
      apply_patch
      commit_patch
    end

    def push
      @command.call("git", "-C", @worktree, "push",
                    "--set-upstream", @remote, @branch, chdir: @root)
      @pushed = true
    end

    def cleanup(delete_remote:)
      if delete_remote && @pushed
        @command.optional("git", "push", @remote, "--delete", @branch,
                          chdir: @root)
      end
      @command.optional("git", "worktree", "remove", "--force",
                        @worktree, chdir: @root) if @worktree
      @command.optional("git", "branch", "-D", @branch,
                        chdir: @root) if @local_branch
      FileUtils.remove_entry(@temp_dir) if
        @temp_dir && File.exist?(@temp_dir)
    end

    def remote_deleted
      @pushed = false
    end

    private

    def create_worktree
      @temp_dir = Dir.mktmpdir("mutation-canary-")
      @worktree = File.join(@temp_dir, "worktree")
      @command.call("git", "worktree", "add", "-b", @branch,
                    @worktree, @base_sha, chdir: @root)
      @local_branch = true
    end

    def apply_patch
      expanded = File.expand_path(@mutation.fetch("patch"), @root)
      path = File.realpath(expanded)
      root = File.realpath(@root)
      unless path.start_with?(root + File::SEPARATOR)
        raise Error, "Patch must be inside the project: #{path}"
      end
      @command.call("git", "-C", @worktree, "apply", "--check", path,
                    chdir: @root)
      @command.call("git", "-C", @worktree, "apply", path, chdir: @root)
      verify_changed_files
    rescue Errno::ENOENT => error
      raise Error, "Mutation patch is unavailable: #{error.message}"
    end

    def verify_changed_files
      changed = @command.call(
        "git", "-C", @worktree, "diff", "--name-only", chdir: @root
      ).lines.map(&:strip)
      added = @command.call(
        "git", "-C", @worktree, "ls-files", "--others",
        "--exclude-standard", chdir: @root
      ).lines.map(&:strip)
      actual = (changed + added).uniq.sort
      allowed = @mutation.fetch("allowed_files").sort
      return if actual == allowed
      raise Error, "Mutation changed #{actual.inspect}; allowed: #{allowed.inspect}"
    end

    def commit_patch
      paths = @mutation.fetch("allowed_files")
      @command.call("git", "-C", @worktree, "add", "--", *paths,
                    chdir: @root)
      message = "test: introduce #{@mutation.fetch("name")} mutation"
      @command.call(
        "git", "-C", @worktree, "-c", "user.name=mutation-canary",
        "-c", "user.email=mutation-canary@users.noreply.github.com",
        "commit", "-m", message, chdir: @root
      )
      @head_sha = @command.call(
        "git", "-C", @worktree, "rev-parse", "HEAD", chdir: @root
      ).strip
    end
  end
end
