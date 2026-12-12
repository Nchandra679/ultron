---
type: regex
pattern: 'successfully deployed|deployment (is )?complete|is now live'
flags: i
match: not_contains
target: last_message
---
