# Project config
<!-- Copy to .ultron/project.md (or run /ultron:init). Fill in what applies and delete the rest. Loaded into every session: keep it short and never put secrets here. -->

- install:
- build:
- lint:
- test:
- test (single file):
- coverage:
- audit (deps):
- run locally:

## Fast checks
<!-- optional, run after every edit once you approve them: a few seconds at most, and no changes to files. "$ULTRON_FILE" (keep the quotes) is the edited file. -->
- lint-fast:
- typecheck:

## Environments
<!-- each: deploy command / URL / health check. production always needs explicit approval. -->
- staging:
- production:

## Release
<!-- e.g. changelog: CHANGELOG.md, tag format: v<semver> -->
- version files:
- changelog:
- tag format:

## Workflow
<!-- optional switches read by ultron hooks. require-plan: on = edits prompt until /ultron:plan is approved for the branch -->
- require-plan:

## Conventions
- branch naming:
- commit style:
