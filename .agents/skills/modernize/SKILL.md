---
name: modernize
description: Assess whether a stale pull request, branch, or worktree still fits its current base. Use when asked to modernize a stale change or rebase it while preserving intent. Supports a local rebase when requested.
---

# Modernize

Recover the original goal from the PR, issue, or plan. Identify the exact head and intended base.
Use the PR's target when it has one. Compare the change and recent base history since divergence.
Use the host's current PR metadata, diff, and reviews where available. Label cached comparisons
and say which parts could not be verified.

Look for an equivalent fix, removed or moved code, changed contracts, and new ownership or
security boundaries. In infrastructure and CI, check affected Terraform addresses and provider
schemas, deployment order, IAM boundaries, and workflow permissions when relevant.

Choose a recommendation based on what you find:

- **REBASE** when the goal and implementation still fit and the base has advanced.
- **REWORK** when the goal still matters and the implementation would conflict with current
  behavior or design. Describe the smallest rewrite that fits.
- **RETIRE** when evidence from the intended base or deployment target shows the goal was met
  or the problem no longer exists.
- **CURRENT** when the change still fits and already includes its current base.

## Apply a requested rebase

Treat `modernize` on its own as an assessment. An explicit rebase request or `modernize apply`
authorizes a local rebase when the evidence supports **REBASE**. Record the original head and
merge base. Refresh the target refs before applying. Honor the repository's branch and worktree
rules. Use an isolated worktree and a new local branch from the recorded head when the source
checkout has user edits, an active Git operation, or a different branch checked out. Report where
the rebased branch lives.

Preserve the intended change and newer base behavior. Stop if conflicts establish that the work
needs redesign or if the identified target changes. Abort a rebase you started if it cannot be
completed safely. Compare the patch series with `git range-diff`, inspect the final diff, and run
focused checks. For IaC, use an authorized plan to check state impact when relevant.

Publishing requires a user request. When a non-fast-forward push is explicitly authorized and
the repository permits it, use an explicit lease on the exact destination ref against its known
pre-rebase remote SHA. Stop on a failed lease and report the newer remote state.

Lead with the recommendation and the strongest evidence. Link the source change, summarize any
local rebase and checks, and name the remaining decision or evidence gap.
