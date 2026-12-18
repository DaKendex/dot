---
name: catch-up
description: Catch up on a paused engineering thread, branch, pull request, Jira ticket, or effort. Use when the user asks to resume or get oriented on a specific piece of work. Reports current evidence and the next step.
---

# Catch up

Give the user enough context to decide whether to resume the work. Keep the briefing read-only.

1. Start from the thread, PR, ticket, effort, or branch the user names. Otherwise use the current
   thread and worktree. Read a named thread through the host's thread tools when available. Verify
   the repository, branch, head, and local edits before associating a PR or ticket. Ask only when
   multiple plausible matches would change the briefing.
2. Recover the intended outcome from the PR, ticket, or discussion. For a named or verified
   matching effort, use `ledger show` to read its brief, recent entries, and refs when available.
   Otherwise use the repo's `PLAN.md`, `DECISIONS.md`, or a targeted Obsidian note if relevant.
3. Check current evidence through the host's PR and CI tools or the repo's usual read-only tools.
   Check PR and ticket state, CI for the current PR head, and effective approval after any head
   change. Distinguish earlier approvals from current review status when validity is unknown.
   Verify whether linked changes addressed the same gap on the intended base or environment.
   Label cached evidence and unavailable sources. A closed PR alone does not show the work is obsolete.

Lead with one sentence on the goal and why it matters. Give the current state with source links,
one to three remaining items if any, and one next step. Recommend continuing, reworking, or
dropping based on the evidence. If the disposition depends on missing evidence, name the check
that would resolve it. Use [modernize](../modernize/SKILL.md) when the user asks for a stale-change
assessment or rebase.
