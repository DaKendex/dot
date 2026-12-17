# wins-local profile template

Copy into `~/.claude/skills/wins-local/SKILL.md` (keep it out of any public repo) and fill in. The
`wins` skill reads the first fenced `yaml` block under `## Profile`.

````markdown
---
name: wins-local
description: Local profile for the wins skill. Loaded by wins; not invoked directly.
---

# wins-local

## Profile

```yaml
owner:
  name: ""            # how notes refer to you, e.g. section "## Weekly Update - <name>"
  github_login: ""    # tells PRs you authored from PRs you only merged
vault: ""             # absolute path, or relative to this file's directory
wins_note:
  pattern: "wins-{YYYY}-q{Q}.md"   # one note per quarter at the vault root
  tags: [meta]
sources:              # notes to harvest; rank 1 is read first and wins ties
  - glob: ""          # relative to vault, e.g. "standups/standup-*.md"
    sections: []      # headings to read, e.g. ["## Decisions"]; [] reads the whole note
    rank: 1
evidence:
  github_orgs: []     # orgs whose PR links count as evidence
  ticket_pattern: ""  # regex for ticket keys, e.g. "ABC-\\d+"
  ticket_url: ""      # prefix that turns a key into a link
levels:               # generic ladder names: Junior, Mid, Senior, Staff, Principal
  current: ""
  target: ""
  beyond: ""
framework:            # optional company leveling framework, used as an overlay
  name: ""
  url: ""
  mapping: {}         # ladder level -> framework level, e.g. {Mid: L4, Senior: L5}
  rows: {}            # competency -> {framework level: "verbatim text"}
reviewers: []         # who reads your reviews, e.g. your manager
focus: []             # areas a reviewer asked for more of
internal_only: []     # terms and categories never written in Resume or Share lines
```
````
