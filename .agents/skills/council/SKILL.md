---
name: council
description: Run an independent multi-perspective review when the user asks for a council on a diff, pull request, Terraform plan, architecture decision, or rollout. Synthesize verified findings and unresolved tradeoffs.
---

# Council

Review the named artifact or decision. When the target is a change, identify the exact head and
base, plan revision, or working-tree diff under review. Give every reviewer the same snapshot,
requirements, constraints, and evidence links. Include local edits only when they are in scope.

Run independent, read-only reviewers in parallel through the host's available delegation tools.
Use the user's model and effort selection rules. Give each reviewer a distinct brief and omit the
other reviewers' conclusions. Use the perspectives relevant to the decision:

- **Correctness and compatibility** checks behavior, callers, edge cases, and validation gaps.
- **Security and trust boundaries** checks identity, permissions, secrets handling, untrusted
  input, and supply-chain controls.
- **Operability and rollout** checks deploy order, blast radius, rollback, and diagnostics. For
  Terraform, check state changes, replacement risk, and environment-specific plans where relevant.

Ask for material findings with evidence, impact, and a proposed fix or decision. For a design,
also ask for the strongest objection and what evidence would resolve it. Cover any unavailable
reviewer's perspective inline and disclose the coverage gap. If delegation is unavailable, do
the review inline and state that the review had no independent delegates.

Wait for any delegates to finish. Verify candidate findings against the reviewed revision,
deduplicate them, and retain disagreements that change the decision. If the target changed during
review, identify the reviewed revision and recheck affected findings. Lead with the highest-impact
findings, followed by a recommendation and open validation gaps. Report scores only when requested
and actually supplied.

A council request is a review. If the user also asks for fixes, address the verified findings,
run focused checks, and use a fresh review round only where the updated evidence warrants it.
