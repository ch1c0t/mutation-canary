module MutationCanary
  class Config
    attr_reader :root, :github, :pull_request, :git, :mutations

    def self.load(path, root: nil)
      root ||= begin
        output, status = Open3.capture2(
          "git", "rev-parse", "--show-toplevel"
        )
        raise Error, "Run mutation-canary inside a Git repository" unless
          status.success?
        output.strip
      end
      root = File.realpath(root)
      config_path = File.expand_path(path, root)
      data = YAML.safe_load(
        File.read(config_path), permitted_classes: [], aliases: false
      )
      new(data, root)
    rescue Psych::Exception, SystemCallError => error
      raise Error, "Could not read config #{path}: #{error.message}"
    end

    def initialize(data, root)
      raise Error, "Config must be a YAML mapping" unless data.is_a?(Hash)
      @root = File.realpath(root)
      @github = mapping(data, "github")
      @pull_request = mapping(data, "pull_request", {})
      @git = mapping(data, "git", {})
      validate_version(data)
      validate_github
      validate_pull_request
      validate_git
      @mutations = validate_mutations(data)
    end

    def mutation(name)
      @mutations.find { |item| item.fetch("name") == name }
    end

    private

    def mapping(data, key, default = nil)
      value = data.fetch(key, default)
      raise Error, "#{key} must be a mapping" unless value.is_a?(Hash)
      value
    end

    def validate_version(data)
      return if data["version"] == 1
      raise Error, "Unsupported config version: #{data["version"].inspect}"
    end

    def validate_github
      provider = @github.fetch("provider", "github-actions")
      raise Error, "Only github-actions is supported" unless
        provider == "github-actions"
      required_string(@github, "workflow")
      required_value(@github.fetch("event", "pull_request"), "github.event")
      if @github.key?("overall_conclusion")
        required_value(@github["overall_conclusion"],
                       "github.overall_conclusion")
      end
      if @github.key?("token_env")
        required_string(@github, "token_env")
      end
      positive_integer(@github.fetch("timeout_seconds", 2400),
                       "github.timeout_seconds")
      positive_integer(@github.fetch("poll_interval_seconds", 10),
                       "github.poll_interval_seconds")
      jobs = @github.fetch("jobs")
      raise Error, "github.jobs must be a non-empty mapping" unless
        jobs.is_a?(Hash) && !jobs.empty?
      jobs.each do |name, conclusion|
        required_value(name, "github.jobs name")
        required_value(conclusion, "github.jobs conclusion")
      end
      artifact = mapping(@github, "artifact")
      required_string(artifact, "name")
      required_string(artifact, "file")
      format = artifact.fetch("format", "rspec-json")
      raise Error, "Unsupported report format: #{format}" unless
        format == "rspec-json"
    end

    def validate_pull_request
      required_value(@pull_request.fetch("base", "main"),
                     "pull_request.base")
      required_value(@pull_request.fetch("branch_prefix",
                                         "mutation-canary"),
                     "pull_request.branch_prefix")
      required_value(@pull_request.fetch("title", "[mutation] %{name}"),
                     "pull_request.title")
      keep = @pull_request.fetch("keep_unexpected", true)
      raise Error, "pull_request.keep_unexpected must be boolean" unless
        [true, false].include?(keep)
    end

    def validate_git
      required_value(@git.fetch("remote", "origin"), "git.remote")
    end

    def validate_mutations(data)
      items = data.fetch("mutations")
      raise Error, "mutations must be a non-empty sequence" unless
        items.is_a?(Array) && !items.empty?
      names = items.map do |item|
        raise Error, "each mutation must be a mapping" unless
          item.is_a?(Hash)
        name = required_string(item, "name")
        unless name.each_char.all? { |char| char.match?(/[A-Za-z0-9._-]/) }
          raise Error, "mutation names may contain letters, digits, dot, _ and -"
        end
        name
      end
      raise Error, "mutation names must be unique" unless
        names.uniq.length == names.length
      items.each { |item| validate_mutation(item) }
      items
    end

    def validate_mutation(item)
      validate_relative_path(required_string(item, "patch"), "patch")
      %w[source spec].each do |key|
        validate_relative_path(item[key], key) if item.key?(key)
      end
      files = item.fetch("allowed_files")
      raise Error, "allowed_files must be a non-empty sequence" unless
        files.is_a?(Array) && !files.empty?
      files.each do |path|
        validate_relative_path(path, "allowed_files path")
      end
      raise Error, "allowed_files entries must be unique" unless
        files.uniq.length == files.length
      failures = item.fetch("expected_failures")
      raise Error, "expected_failures must be a non-empty sequence" unless
        failures.is_a?(Array) && !failures.empty?
      failures.each do |failure|
        raise Error, "each expected failure must be a mapping" unless
          failure.is_a?(Hash)
        required_string(failure, "example")
        required_string(failure, "assertion")
      end
    end

    def validate_relative_path(value, label)
      required_value(value, label)
      parts = value.split("/")
      if Pathname.new(value).absolute? || parts.include?("..")
        raise Error, "#{label} must be a safe relative path"
      end
    end

    def required_string(hash, key)
      value = hash.fetch(key)
      required_value(value, key)
      raise Error, "#{key} must be a string" unless value.is_a?(String)
      value
    end

    def required_value(value, name)
      return value if value.is_a?(String) && !value.strip.empty?
      raise Error, "#{name} must be a non-empty string"
    end

    def positive_integer(value, name)
      return value if value.is_a?(Integer) && value.positive?
      raise Error, "#{name} must be a positive integer"
    end
  end
end
