require "rubygems"
require_relative "spec_helper"

RSpec.describe "mutation-canary gem" do
  subject(:gemspec) do
    Gem::Specification.load("mutation-canary.gemspec")
  end

  it "packages the command and library" do
    expect(gemspec.executables).to eq(["mutation-canary"])
    expect(gemspec.files).to include(
      "bin/mutation-canary",
      "lib/mutation_canary.rb",
      "lib/mutation_canary/version.rb"
    )
  end

  it "requires Ruby 4.1" do
    requirement = gemspec.required_ruby_version
    expect(requirement).to be_satisfied_by(Gem::Version.new("4.1.0"))
    expect(requirement).not_to be_satisfied_by(Gem::Version.new("4.2.0"))
  end
end
