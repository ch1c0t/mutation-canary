require_relative "lib/mutation_canary/version"

Gem::Specification.new do |spec|
  spec.name = "mutation-canary"
  spec.version = MutationCanary::VERSION
  spec.summary = "Verify mutation detection in pull request CI"
  spec.description = <<~DESCRIPTION
    A standalone CLI that verifies deliberate regressions are detected
    by a project's normal pull-request CI and test reports.
  DESCRIPTION
  spec.authors = ["ch1c0t"]
  spec.homepage = "https://github.com/ch1c0t/mutation-canary"
  spec.required_ruby_version = Gem::Requirement.new(">= 4.1", "< 4.2")
  spec.files = Dir.chdir(__dir__) do
    Dir["README.md", "bin/mutation-canary", "lib/**/*.rb"]
  end
  spec.bindir = "bin"
  spec.executables = ["mutation-canary"]
  spec.require_paths = ["lib"]
  spec.metadata = { "source_code_uri" => spec.homepage }
end
