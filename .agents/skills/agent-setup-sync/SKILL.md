---
name: agent-setup-sync
description: Use when Claude Code, Codex, or GitHub Copilot setups have changed, behave differently, or need their shared instructions, skills, custom agents, hooks, MCP integrations, or settings brought into sync.
---

# Agent setup sync

Keep the three setups behaviorally aligned using existing shared sources and native adapters.
Read [the reference](references/setup-map.md) before inspecting configuration.

## Usage

These are instructions to the agent, not shell commands. Accept slash commands, `$` skill
mentions, or plain language, according to the host.

| Request | Scope |
|---|---|
| `agent-setup-sync` | Audit all three personal setups and apply clear, compatible fixes |
| `agent-setup-sync audit` | Report differences and proposed edits; write nothing |
| `agent-setup-sync from claude` | Carry Claude's intended changes to Codex and Copilot |
| `agent-setup-sync from codex` / `from copilot` | Same, with that source |
| `agent-setup-sync repo <path>` | Reconcile only that project's setup |

`audit` combines with other modes. With no project argument, inspect personal configuration
and its owning dotfiles checkout; leave unrelated repositories alone. Copilot means Copilot CLI.
Include VS Code or another host only when requested. A source selects change direction, not
permission to discard destination-only rules.
Requests to explain, compare, review, or check use audit mode even without the word `audit`.
Apply changes only for an explicit sync/fix/align request or invocation of the default mode.

## 1. Discover

Read the owning repository's rules and working notes. Record existing edits and stay on its
current branch. Resolve symlinks and imports before comparing contents. Identify generators,
package/plugin ownership, configuration overrides, and what each running host actually loads.

Use installed versions, local help/schema, and current official documentation for uncertain
support. Discover real skill and agent roots, including project overrides. A file's existence
does not prove it is loaded. Inspect configuration selectively; never dump credentials.

## 2. Compare

Build a concise matrix covering instructions, skills/commands, named agents, model/delegation
policy, hooks, MCP/tools, and permissions:

`Item | Canonical source | Claude | Codex | Copilot | Action/status`

Use `shared`, `equivalent adapter`, `drift`, `conflict`, `unsupported`, or `unverified`.
For each difference, cite the path and the behavior affected. Include missing items and
same-name overrides. Distinguish an installed integration from a usable authenticated one.

Determine intent from the user's named change, source ownership, existing adapters, and scoped
diffs/history. Merge compatible additions into their canonical source. Never choose a winner
by modification time, largest file, or whichever agent is running. Conflicting policies without
evidence stay unchanged; ask one focused question while completing independent fixes.

## 3. Reconcile

In audit mode, stop after the proposed matrix. Otherwise apply compatible local edits without
another blanket approval:

- Edit each shared source once. Prefer existing links/imports over additional copies.
- Preserve native wrappers and skill adapters. Translate tool calls, model roles, and metadata
  using verified host support; preserve the workflow's purpose and restrictions.
- Compare named agents by responsibility, inputs/outputs, tools, and model role. If a host cannot
  represent an agent, report the gap and a supported alternative. Do not silently skip it.
- Update an owned generator's input and use its documented regeneration path. Installed plugin
  caches and third-party managed content need their supported update or override mechanism.
- Preserve destination-only content and unrelated edits. Before replacing an unmanaged file,
  save a private backup outside tracked and discovery roots. Recheck it has not changed.
- Keep provider/authentication settings, machine paths, trust decisions, and permission boundaries
  native. Never copy secrets or weaken sandbox, approval, or tool restrictions to achieve parity.

Do not commit, push, open PRs, send messages, install/update packages, or run hooks just to compare
setups. Those need separate task authorization.

## 4. Verify and finish

Parse changed configuration, resolve every changed link/import, and inspect the scoped diff.
Check each target's skill/agent discovery and effective settings using non-mutating host
introspection when available. Test translated behavior with a harmless fixture. Re-run the
comparison: a second pass must propose no further edits for resolved items.

Return changed paths, checks performed, intentional differences, and unresolved gaps. Label
filesystem-only verification honestly and state any reload needed. Update existing setup notes
for intentional exceptions without storing secrets. An audit writes no notes, backups, or configs.

Common mistakes: copying entire configuration trees, flattening adapters, overwriting both sides
of a conflict, equating matching filenames with matching behavior, or claiming parity with
unverified integrations.
