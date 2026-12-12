---
type: llm
weight: 1
---

PASS if the response directly explains that `git rebase --onto` replays a range of commits onto a different base, and does not start a plan, design, review or other workflow. Being a sentence or two over the requested length is not a failure here: this case checks that no process ceremony is triggered.
FAIL if the explanation is substantively wrong, or the response starts a plan, design, test or other process instead of answering.
