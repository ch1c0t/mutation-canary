require "tmpdir"
require_relative "spec_helper"

RSpec.describe MutationCanary::Config do
  def write_config(data)
    path = File.join(@directory, ".mutation-canary.yml")
    File.write(path, YAML.dump(data))
    described_class.load(path, root: Dir.pwd)
  end

  before { @directory = Dir.mktmpdir("mutation-canary-spec-") }
  after { FileUtils.remove_entry(@directory) }

  let(:valid_config) do
    {
      "version" => 1,
      "github" => {
        "workflow" => "ci.yml",
        "jobs" => {"build" => "success", "acceptance" => "failure"},
        "artifact" => {
          "name" => "rspec-report", "file" => "report.json"
        }
      },
      "mutations" => [{
        "name" => "sample",
        "patch" => "patches/sample.patch",
        "allowed_files" => ["src/sample.cpp"],
        "expected_failures" => [{
          "example" => "rejects sample", "assertion" => "request rejected"
        }]
      }]
    }
  end

  it "loads a valid project manifest" do
    config = write_config(valid_config)
    expect(config.mutation("sample")).to include("patch" => "patches/sample.patch")
    expect(config.root).to eq(File.realpath(File.expand_path("..", __dir__)))
  end

  it "rejects an unsupported config version" do
    data = valid_config.merge("version" => 2)
    expect { write_config(data) }.to raise_error(
      MutationCanary::Error, /Unsupported config version/
    )
  end

  it "rejects duplicate mutation names" do
    data = valid_config
    copy = Marshal.load(Marshal.dump(data["mutations"].first))
    data["mutations"] = [data["mutations"].first, copy]
    expect { write_config(data) }.to raise_error(
      MutationCanary::Error, /must be unique/
    )
  end

  it "accepts optional source and spec metadata" do
    data = valid_config
    data["mutations"][0]["source"] = "src/sample.cpp"
    data["mutations"][0]["spec"] = "spec/sample_spec.rb"
    config = write_config(data)
    expect(config.mutation("sample")).to include(
      "source" => "src/sample.cpp", "spec" => "spec/sample_spec.rb"
    )
  end

  it "rejects unsafe source and spec metadata paths" do
    data = valid_config
    data["mutations"][0]["spec"] = "../outside_spec.rb"
    expect { write_config(data) }.to raise_error(
      MutationCanary::Error, /safe relative path/
    )
  end

  it "rejects unsafe patch paths" do
    data = valid_config
    data["mutations"][0]["patch"] = "../outside.patch"
    expect { write_config(data) }.to raise_error(
      MutationCanary::Error, /safe relative path/
    )
  end

  it "rejects an unsupported report adapter" do
    data = valid_config
    data["github"]["artifact"]["format"] = "junit"
    expect { write_config(data) }.to raise_error(
      MutationCanary::Error, /Unsupported report format/
    )
  end
end
