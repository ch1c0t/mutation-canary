require "rbconfig"
require_relative "spec_helper"

RSpec.describe MutationCanary::Command do
  subject(:command) { described_class.new }

  it "returns successful command output" do
    output = command.call(
      RbConfig.ruby, "-e", "print 'ready'", chdir: Dir.pwd
    )
    expect(output).to eq("ready")
  end

  it "raises for unsuccessful commands" do
    expect do
      command.call(RbConfig.ruby, "-e", "exit 7", chdir: Dir.pwd)
    end.to raise_error(MutationCanary::Error) { |error|
      expect(error.message).to include("Command failed (7)")
    }
  end
end
