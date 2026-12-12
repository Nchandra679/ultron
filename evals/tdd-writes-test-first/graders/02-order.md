---
type: tool_order
before: { tool: Write, input_match: '"file_path"\s*:\s*"[^"]*slugify\.(test|spec)\.[cm]?js"' }
after: { tool: Write, input_match: '"file_path"\s*:\s*"[^"]*slugify\.[cm]?js"' }
weight: 2
---
