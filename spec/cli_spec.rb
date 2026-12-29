require_relative "spec_helper"

RSpec.describe MutationCanary::CLI do
  it "prints the version with the long option" do
    expect do
      expect(described_class.run(["--version"])).to eq(0)
    end.to output("mutation-canary #{MutationCanary::VERSION}\n").to_stdout
  end

  it "prints the version with the short option" do
    expect do
      expect(described_class.run(["-v"])).to eq(0)
    end.to output("mutation-canary #{MutationCanary::VERSION}\n").to_stdout
  end

  it "does not load configuration for version output" do
    expect do
      described_class.run(["--config", "missing.yml", "--version"])
    end.to output("mutation-canary #{MutationCanary::VERSION}\n").to_stdout
  end
end
