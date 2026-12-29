require_relative "spec_helper"

RSpec.describe MutationCanary::GitHubActions do
  let(:config) do
    Struct.new(:root, :github, :pull_request).new(
      Dir.pwd, {}, {"title" => "[mutation] %{name}"}
    )
  end
  let(:workspace) do
    Struct.new(:base, :branch).new(
      "main", "mutation-canary/run/protocol-version"
    )
  end
  let(:command) do
    Class.new do
      attr_reader :arguments

      def call(*arguments, chdir:)
        @arguments = arguments
        "https://github.com/example/project/pull/123\n"
      end
    end.new
  end
  let(:mutation) do
    {
      "name" => "protocol-version",
      "source" => "src/protocol.cpp",
      "spec" => "spec/acceptance/protocol_version_spec.rb",
      "expected_failures" => [
        {"example" => "rejects unsupported protocol versions",
         "assertion" => "expected rejected request"},
        {"example" => "rejects invalid input",
         "assertion" => "expected invalid request"}
      ]
    }
  end

  it "creates a readable Markdown description" do
    actions = described_class.new(config, command)
    expect do
      actions.create_pull_request(workspace, mutation)
    end.to output(
      "Opened https://github.com/example/project/pull/123\n"
    ).to_stdout

    body = command.arguments.fetch(
      command.arguments.index("--body") + 1
    )
    expect(body).to include("Source: `src/protocol.cpp`")
    expect(body).to include(
      "Targeted acceptance spec: " \
      "`spec/acceptance/protocol_version_spec.rb`"
    )
    expect(body).to include(
      "Expected failures:\n- `rejects unsupported protocol versions`: " \
      "`expected rejected request`\n- `rejects invalid input`: " \
      "`expected invalid request`"
    )
    expect(body).not_to include("; - ")
  end
end
