---
name: release
description: Use when preparing a versioned release: version bump, changelog, tag, release notes, pre-release checks.
---
# Release

1. Confirm the target branch is clean, up to date, and CI is green.
2. Determine the bump from the commits since the last tag (semver: breaking = major, feature = minor, fix = patch). Show the reasoning.
3. Update version files and `CHANGELOG.md` (Added / Changed / Fixed / Removed / Security), grouped from commit/PR history.
4. Run `verify` plus any build/package step from `.ultron/project.md`.
5. Draft release notes: highlights, breaking changes, upgrade steps.
6. STOP and show the user the version, changelog, and tag. Only tag, push, or publish after explicit approval.
7. Record the rollback path (previous tag/artifact).

Output: the version and its reasoning, the changelog entry, the tag name, the release notes, and the rollback path.
Done when: the user approved the version, changelog and tag, and nothing was tagged, pushed or published before that yes. If not yet approved, everything is drafted and you stopped at step 6.
