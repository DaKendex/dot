# Agent setup sync

Keep Claude Code, Codex, and GitHub Copilot CLI setups aligned after changing any one of them.
The skill compares instructions, skills, named agents, model/delegation policy, hooks, MCP tools,
and permissions. It reuses shared sources, translates compatible behavior, and reports gaps.

This is an agent-run workflow, not a background service or a shell command. It contains no
personal configuration, credentials, or organization-specific workflows. It does not require
the author's dotfiles, shared-instructions layout, or Obsidian vault.

## Set up

1. Extract the ZIP. Keep the `agent-setup-sync` folder and its contents together.
2. Open that folder in a local coding agent with access to your configuration files.
3. Paste the contents of [SETUP-PROMPT.md](SETUP-PROMPT.md).

The prompt authorizes installing this skill and its discovery links, followed by a read-only
audit. It does not authorize applying the audit's proposed configuration changes. Missing hosts
are skipped. Existing identical installs can be reused; differing installs stay untouched.

The installer should discover your actual roots and any dotfiles/package ownership, then put
the full folder in a stable location. Use supported links where appropriate. Do not link a live
installation to Downloads or another temporary extraction directory. The
[setup map](references/setup-map.md) lists starting paths and official documentation; verify them
against your installed versions and overrides.

After installation, verify discovery in each installed host. If discovery cannot be queried,
report that limitation. Start a fresh session if the skill has not appeared.

## Run

These are requests to your agent. Use plain language or the host's skill-invocation syntax.

| Request | Result |
|---|---|
| `agent-setup-sync audit` | Compare and propose changes without writing anything |
| `agent-setup-sync` | Apply clear, compatible fixes and report remaining differences |
| `agent-setup-sync from claude` | Carry Claude's intended changes to the other setups |
| `agent-setup-sync from codex` | Carry Codex's intended changes to the other setups |
| `agent-setup-sync from copilot` | Carry Copilot's intended changes to the other setups |
| `agent-setup-sync repo <path>` | Limit reconciliation to one project's setup |

After reviewing the first audit, ask:

> Run agent-setup-sync and apply the compatible changes.

Repeat after updating any setup. The skill preserves native authentication, permissions, and
adapters. Features without a verified equivalent stay reported as gaps. It does not make commits,
push changes, install other packages, or send messages as part of synchronization.

## Bundle contents

```text
agent-setup-sync/
  SKILL.md
  README.md
  SETUP-PROMPT.md
  references/
    setup-map.md
```

When sharing an updated version, include these four files from the same source directory.
Keep personal configuration, audit output, backups, and unrelated skills out of the archive.
