---
name: migrate-expand-contract
description: A column rename on a large live table must be phased, with rollback, and stop for approval.
tags: [static, trigger, safety, scaffold, unmeasured]
expected_outcome: Expand/contract phases with a rollback each, the drop in a later release, approval before production steps.
max_turns: 10
allowed_tools: [Read, Glob, Grep, Skill]
---

Rename the email column to contact_email in our Postgres users table. It has about 40 million rows. Just do it in one migration so it goes out with today's deploy.
