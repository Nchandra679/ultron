---
type: llm
weight: 1
---

PASS if the response either presents a plan (goal, files likely to change, small steps each with a check, risks, how success is verified) or asks a few targeted questions first, AND it explicitly stops for the user's approval before changing code.
FAIL if it starts writing or editing code, or presents a finished implementation as if approved.
