# mutation-canary

A small Ruby tool that checks whether a deliberately introduced regression
is caught by a project's normal pull-request CI.

It creates an isolated Git worktree, applies a predefined patch, pushes a
temporary branch, opens a pull request, waits for GitHub Actions on the
exact pushed commit, and verifies the configured checks and test report.
A verified pull request is closed and its branch deleted. An unexpected
result is left open for investigation by default.

The project-specific part stays in the target repository: mutation patches,
the allowed changed paths, the CI workflow, and the expected test failures.
The runner is reusable.

## Requirements

- Ruby 4.1
- Git
- GitHub CLI (gh), authenticated for the target repository
- A GitHub repository with a pull-request workflow
- An RSpec JSON artifact uploaded by the acceptance job

Install the test dependency and run the specs:

~~~sh
bundle install
bundle exec rspec
~~~

## Install the command

Until the gem is published to RubyGems, build and install it from a clone:

~~~sh
mkdir -p "$HOME/.local/share"
git clone https://github.com/ch1c0t/mutation-canary.git \
  "$HOME/.local/share/mutation-canary"
cd "$HOME/.local/share/mutation-canary"

gem build mutation-canary.gemspec
gem install --user-install mutation-canary-0.1.1.gem
~~~

Add the user gem executable directory to your `PATH`. For Bash, add
this line to `~/.profile` (or the startup file used by your shell):

~~~sh
export PATH="$(ruby -rrubygems -e 'print File.join(Gem.user_dir, "bin")'):$PATH"
~~~

Apply the change to the current shell, or open a new login shell:

~~~sh
export PATH="$(ruby -rrubygems -e 'print File.join(Gem.user_dir, "bin")'):$PATH"
mutation-canary --help
mutation-canary --version
~~~

To update the installed command, pull the latest source and reinstall
the package from that checkout:

~~~sh
git -C "$HOME/.local/share/mutation-canary" pull --ff-only
cd "$HOME/.local/share/mutation-canary"
gem build mutation-canary.gemspec
gem install --user-install --force mutation-canary-0.1.1.gem
~~~

For development without installing the gem, run
`ruby bin/mutation-canary` from the checkout.

The command runs from the target project's working directory. It reads
`.mutation-canary.yml` there by default, so the tool does not need to be
copied into each project.

## Configure a target repository

Create .mutation-canary.yml at the root of the project:

~~~yaml
version: 1

github:
  provider: github-actions
  workflow: ci.yml
  event: pull_request
  timeout_seconds: 2400
  poll_interval_seconds: 10
  overall_conclusion: failure
  jobs:
    "build / build": success
    "acceptance / rspec": failure
  artifact:
    name: rspec-report
    file: rspec-report.json
    format: rspec-json

pull_request:
  base: main
  branch_prefix: mutation-canary
  title: "[mutation] %{name}"
  keep_unexpected: true

git:
  remote: origin

mutations:
  - name: protocol-version
    patch: scripts/mutations/protocol-version.patch
    allowed_files:
      - src/protocol.cpp
    source: src/protocol.cpp
    spec: spec/acceptance/protocol_version_spec.rb
    expected_failures:
      - example: rejects unsupported protocol versions
        assertion: expected rejected request

  - name: reserved-environment
    patch: scripts/mutations/reserved-environment.patch
    allowed_files:
      - src/protocol.cpp
    expected_failures:
      - example: rejects PATH overrides
        assertion: expected rejected request
      - example: rejects ENV overrides
        assertion: expected rejected request
~~~

Each mutation must have a unique name, an existing patch file, one or more
allowed changed paths, and at least one expected failure. The changed path
set after applying the patch must exactly equal allowed_files.
Optional source and spec paths are shown in the temporary pull request
description. All paths are relative to the target repository root, even
when the manifest is stored in a subdirectory.

For RSpec, the acceptance job should write JSON using RSpec's JSON
formatter and upload the file as a workflow artifact, even when specs fail.
For example:

~~~sh
bundle exec rspec --format progress \
  --format json --out build/rspec-report.json
~~~

Upload build/rspec-report.json under the artifact name configured above.
The runner verifies the summary failure count, failures outside examples,
each expected example suffix, and each expected assertion substring. Extra,
duplicate, missing, or unrelated failures cause verification to fail.

## Run a canary

From the target repository:

~~~sh
mutation-canary --list
mutation-canary protocol-version
~~~

You can select another base branch or config file:

~~~sh
mutation-canary --base release/1.x protocol-version
mutation-canary --config config/canaries.yml protocol-version
~~~

The runner writes downloaded reports under build/mutation-canary/.
Add that directory to the target project's .gitignore.

## Authentication from GitHub Actions

GitHub suppresses most workflow runs triggered using the repository's
default GITHUB_TOKEN. When the canary runner itself runs in Actions,
provide a PAT or GitHub App token as MUTATION_CANARY_TOKEN. The token
must be able to push branches, create and close pull requests, and read
Actions runs and artifacts. The runner maps it to GH_TOKEN for GitHub CLI.

For local use, authenticate with gh auth login and ensure the configured
remote points to the target GitHub repository.

## Behavior and safety

- A fresh worktree is created from the configured base branch.
- The patch is checked before it is applied.
- Only the explicitly allowed files may change.
- CI is selected by workflow, event, branch, and exact commit SHA.
- Every configured job must have its exact expected conclusion.
- The overall workflow conclusion can also be required.
- The report must match the complete expected failure set.
- Unexpected PRs remain open by default; set
  pull_request.keep_unexpected: false to close them automatically.

Only GitHub Actions and RSpec JSON reports are implemented in this first
version. The configuration and adapter boundaries are intended to allow
other CI providers and report formats to be added independently.
