# Design

The runner separates project configuration from execution adapters.

- Config parses and validates the versioned YAML manifest.
- GitWorkspace fetches a base, creates a disposable worktree, applies
  one patch, enforces the allowed-path set, commits, and pushes.
- GitHubActions owns GitHub CLI authentication, pull-request lifecycle,
  exact-SHA workflow polling, job inspection, and artifact download.
- RSpecJSONReport verifies the complete expected failure set.
- Runner coordinates the lifecycle and preserves unexpected PRs.

The first release intentionally supports one provider and one report
format. It does not generate mutations: patches describe meaningful
failure modes and belong to the target project.
