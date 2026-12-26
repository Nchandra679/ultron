<!--
Keep it small, and open it against main. See https://github.com/Nchandra679/ultron/blob/main/CONTRIBUTING.md
Do not report or describe an unfixed vulnerability here. Report it privately: https://github.com/Nchandra679/ultron/security/advisories/new
Leave out real secrets and private code.
-->

## Summary

<!-- What changed? -->

## Why

<!-- What problem does this solve? Link an issue if there is one, e.g. "Fixes #12". -->

## How tested

<!-- What you ran and the result. Say what you did not test. -->

## Risks

<!-- What could break, or behave differently for users? Write "None" if nothing. -->

## Checklist

<!-- Tick what you did. Delete lines that do not apply. -->

- [ ] `bash tests/run.sh` passes
- [ ] Guard fix: added a case to `tests/guard-bash.cases`
- [ ] Changed `skills/`, `agents/`, `commands/`, `hooks/`, `scripts/`, `rules/` or `templates/`: bumped `version` in `.claude-plugin/plugin.json` and added a `CHANGELOG.md` entry
- [ ] Changed behaviour: updated `README.md`, `docs/` and script header comments to match
