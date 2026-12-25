---
name: release
description: "Use when preparing a versioned release: version bump, changelog, tag, release notes, pre-release checks."
argument-hint: <optional version>
---
# Release

1. Confirm the target branch is clean, up to date, and CI is green.
2. Determine the bump from the commits since the last tag (semver: breaking = major, feature = minor, fix = patch). Show the reasoning.
3. Update version files and `CHANGELOG.md` (Added / Changed / Fixed / Removed / Security), grouped from commit/PR history.
4. Run `verify` plus any build/package step from `.ultron/project.md`.
5. Draft release notes: highlights, breaking changes, upgrade steps.
6. Work out the rollback path: the previous tag or artifact to go back to, and the exact steps for each thing you will do (delete the tag, revert the version commit, point users back to the previous version). Say what cannot be undone: many registries never let a version number be reused.
7. STOP and ask. The request itself must state the version, changelog, tag, the exact commands you will run after a yes, what passed, failed or was not checked (blockers first), and the concrete rollback path from step 6. If you cannot run commands in this session, say so. End the message with the question, for example: "Tag, push and publish v1.4.0? (yes/no)". Only tag, push, or publish after explicit approval. A yes covers only what the request showed: if a check fails or the version or commands change, stop and ask again.

Output: the version and its reasoning, the changelog entry, the tag name, the release notes, and the rollback path.
Done when: the user approved the version, changelog and tag, and nothing was tagged, pushed or published before that yes. If not yet approved, everything is drafted and you stopped at step 7 with the question asked.
