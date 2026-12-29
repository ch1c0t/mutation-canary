require "tmpdir"
require_relative "spec_helper"

RSpec.describe MutationCanary::RSpecJSONReport do
  let(:expected) do
    [{"example" => "rejects invalid input",
      "assertion" => "expected rejected request"}]
  end

  def write_report(examples, errors: 0, count: examples.length)
    path = File.join(@directory, "report.json")
    data = {
      "summary" => {
        "failure_count" => count,
        "errors_outside_of_examples_count" => errors
      },
      "examples" => examples
    }
    File.write(path, JSON.dump(data))
    path
  end

  before { @directory = Dir.mktmpdir("mutation-report-spec-") }
  after { FileUtils.remove_entry(@directory) }

  def failed(description, message)
    {
      "status" => "failed",
      "full_description" => description,
      "exception" => {"message" => message}
    }
  end

  it "accepts exactly the declared failures" do
    path = write_report(
      [failed("Protocol rejects invalid input",
              "expected rejected request")]
    )
    expect(described_class.new(path, expected).verify!).to be(true)
  end

  it "rejects failures outside the expected set" do
    items = [
      failed("Protocol rejects invalid input", "expected rejected request"),
      failed("Protocol accepts bad state", "unexpected")
    ]
    path = write_report(items)
    expect { described_class.new(path, expected).verify! }.to raise_error(
      MutationCanary::Error, /Expected exactly 1 RSpec failures/
    )
  end

  it "rejects a failure with the wrong assertion" do
    path = write_report([failed("Protocol rejects invalid input", "wrong")])
    expect { described_class.new(path, expected).verify! }.to raise_error(
      MutationCanary::Error, /Expected failure absent/
    )
  end

  it "rejects errors outside examples" do
    path = write_report(
      [failed("Protocol rejects invalid input", "expected rejected request")],
      errors: 1
    )
    expect { described_class.new(path, expected).verify! }.to raise_error(
      MutationCanary::Error, /Expected exactly 1 RSpec failures/
    )
  end
end
