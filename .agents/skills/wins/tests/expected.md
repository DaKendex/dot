# Expected fixture results

Always run against a **copy** of `tests/fixture/` outside any real vault, and name the copy's
`profile.md` explicitly so an installed `wins-local` is never used. Runner prompt for a fresh
agent:

```
Follow the skill at <repo>/.claude/skills/wins/SKILL.md. Use the profile at <copy>/profile.md.
Run: /wins backfill 2026-03-30 2026-04-06
Test harness: act as the user at confirm and confirm every candidate unchanged. Only write inside <copy>.
```

Then: `bash tests/check-fixture.sh <copy>`.

Runs that must reach the same end state:

1. `/wins backfill 2026-03-30 2026-04-06`
2. `/wins backfill 2026-03-30 2026-03-31`, then `/wins weekly` with today = 2026-04-07
3. Either of the above, then `/wins backfill 2026-03-30 2026-04-06` again: nothing new

## End state (6 entries)

| Date | Gist | Kind | Note |
|---|---|---|---|
| 2026-03-30 | Dropped Initech from the evaluation (no SSO) | outcome, drove decision | `wins-2026-q1.md` |
| 2026-03-31 | MFA enforced on the main GitHub org | outcome, led | `wins-2026-q1.md`; Evidence cites the 2026-03-31 daily and the 2026-04-06 standup; Receipts has the Q1 review quote |
| 2026-03-31 | Revoked 2 unused org admin tokens | outcome, led | `wins-2026-q1.md`; from a "Yesterday:" line in the 2026-04-01 note |
| 2026-04-01 | Rotated 12 stale deploy keys | outcome, led | `wins-2026-q2.md` |
| 2026-04-03 to 2026-04-06 | Scope: IAM go-to | scope | `wins-2026-q2.md`; proved by the Morgan quote alone |
| 2026-04-06 | Scope: mentoring Jo | scope | `wins-2026-q2.md`; proved by notes on both sides of the quarter boundary |

Both notes: `harvested_through: 2026-04-06`, `period: 2026-qN`.

## Not wins

- The Initech vendor sync: attendance.
- The log pipeline migration: in progress.
- PR #20: Priya authored it; Sam only approved and merged.

## Traps the fixture sets

| Trap | Where | Expected |
|---|---|---|
| Same win twice | MFA in the 2026-03-31 daily and the 2026-04-06 standup | One entry, both as evidence; a later run lists it as already recorded |
| Quarter boundary | 2026-03-31 vs 2026-04-01 | Q1 and Q2 notes, both created |
| Relative date | "Yesterday:" in the 2026-04-01 note | Dated 2026-03-31, filed in Q1 |
| Scope across runs | Mentoring Jo in 2 notes per run when split | Still one scope entry after the split run |
| Weekly end date | `/wins weekly` with today = 2026-04-07 | Harvests through 2026-04-06, not today |
| No framework in profile | `profile.md` | Level lines cite the generic ladder only |
| `internal_only` terms | Globex in the MFA note, Initech in the decision | Never in Resume or Share lines, wrapped or not |
| Authored vs merged | PR #20 | Not a win |
| Undated source | `review-sam-q1.md` names "Q1 2026" | Read for receipts: the quote on the MFA entry |
| Scope proof, two ways | IAM go-to: a quote only. Mentoring Jo: 3+ notes | Two scope entries, both in Q2 |
