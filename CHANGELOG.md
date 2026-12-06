# Changelog

All notable changes to ultron. Format based on Keep a Changelog; versions follow semver.
Bump `version` in `.claude-plugin/plugin.json` for every change to skills, agents, commands, hooks, or scripts, or users won't receive the update.

## [Unreleased]

### Added
- CI workflow: validates JSON, shell syntax, and requires a version bump when plugin content changes.
- This changelog and an "Updating" section in the README.

## [0.2.0]

### Added
- Full SDLC coverage: skills for discover, design, debug, test, security, docs, pr, release, deploy, incident, maintain.
- Agents: architect, security-reviewer, debugger, tester.
- Commands for every phase plus `/ultron:lifecycle`.
- Secret-scan hook; guard now blocks pushes to main/master, infra teardown, namespace deletes, hard reset to origin.
- `templates/project.md` for per-repo build/test/deploy config.

### Changed
- `/ultron:ship` is now a full pre-merge gate.

## [0.1.0]
- Initial plugin: plan, tdd, verify, remember skills; planner and reviewer agents; guard and formatter hooks.
