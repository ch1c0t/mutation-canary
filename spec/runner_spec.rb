require "tmpdir"
require_relative "spec_helper"

RSpec.describe MutationCanary::Runner do
  let(:root) { Dir.mktmpdir("mutation-canary-runner-") }
  let(:mutation) do
    {"name" => "sample", "expected_failures" => []}
  end
  let(:config) do
    double(
      root: root,
      github: {
        "overall_conclusion" => "failure",
        "jobs" => {"build" => "success", "acceptance" => "failure"}
      },
      pull_request: {"keep_unexpected" => true}
    )
  end
  let(:workspace) do
    double(
      branch: "mutation-canary/run/sample", base: "main",
      head_sha: "abc123", run_tag: "run"
    )
  end
  let(:github) { double("github") }
  let(:report) { double("report", verify!: true) }

  before do
    allow(config).to receive(:mutation).with("sample").and_return(mutation)
    allow(MutationCanary::GitWorkspace).to receive(:new).
      and_return(workspace)
    allow(MutationCanary::GitHubActions).to receive(:new).
      and_return(github)
    allow(github).to receive(:authenticate)
    allow(github).to receive(:create_pull_request).and_return(
      "https://github.com/example/project/pull/1"
    )
    allow(github).to receive(:wait_for_ci).and_return("databaseId" => 7)
    allow(github).to receive(:details).and_return(
      "conclusion" => "failure",
      "jobs" => [
        {"name" => "build", "conclusion" => "success"},
        {"name" => "acceptance", "conclusion" => "failure"}
      ],
      "url" => "https://github.com/example/project/actions/runs/7"
    )
    allow(github).to receive(:download_report).and_return("report.json")
    allow(github).to receive(:close_pull_request)
    allow(workspace).to receive(:prepare)
    allow(workspace).to receive(:push)
    allow(workspace).to receive(:remote_deleted)
    allow(workspace).to receive(:cleanup)
    allow(MutationCanary::RSpecJSONReport).to receive(:new).
      and_return(report)
  end

  after { FileUtils.remove_entry(root) }

  it "prints the former PASS and expected-check summary" do
    expect do
      described_class.new(config).run("sample")
    end.to output(
      /RSpec report: report\.json\nBuild: success; acceptance: expected failure\nCI: https:\/\/.*\nPASS: sample was detected by the expected PR checks\./
    ).to_stdout
  end
end
