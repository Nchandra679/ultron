# Common standards
- Read before you edit; prefer small, reviewable diffs.
- Never commit secrets. Never disable tests to get green.
- Run tests/lint before claiming completion.
- Ask before destructive or irreversible actions.
- Lifecycle: discover -> design -> plan -> test/implement -> ship -> pr -> release -> deploy -> incident -> maintain. Use the matching ultron skill for the phase.
- Never push, merge, tag, publish, or deploy without explicit user approval in the current conversation.
- Production actions (deploy, rollback, data changes) are always confirmed first and never run silently.
- Never print or log secrets. Keep project artifacts in `.ultron/`.
