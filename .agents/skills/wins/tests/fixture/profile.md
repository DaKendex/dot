---
name: wins-fixture
description: Fixture profile for the wins skill tests. Loaded by wins; not invoked directly.
---

# Fixture profile

Fictional owner and company, used only by `tests/check-fixture.sh`.

## Profile

```yaml
owner: {name: "Sam Rivera", github_login: "srivera"}
vault: "./"
wins_note: {pattern: "wins-{YYYY}-q{Q}.md", tags: [meta]}
sources:
  - {glob: "standups/standup-*.md", sections: ["## Weekly Update - Sam"], rank: 1}
  - {glob: "daily/*.md", sections: ["## Decisions", "## Standup draft"], rank: 2}
  - {glob: "review-*.md", sections: [], rank: 3}
evidence: {github_orgs: [example-org], ticket_pattern: "", ticket_url: ""}
levels: {current: "Mid", target: "Senior", beyond: "Staff"}
reviewers: [Morgan]
focus: []
internal_only: [Globex, Initech, customer names, incident details]
```
