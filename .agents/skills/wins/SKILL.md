---
name: wins
description: Use when tracking career wins or impact, prepping a self-review, performance review, or promotion case, drafting resume bullets, or looking for work worth a talk, post, or demo. Works from an Obsidian vault's daily and weekly notes. Also for /wins.
---

# Wins

One evidence-backed record of the owner's impact, harvested from notes the vault already has and
judged against a generic engineering ladder. It feeds four uses: self-review, promo conversations,
resume bullets, and stories worth sharing. "Bar raiser" framing: show work at the next level, and
call out work past it.

This skill reads notes and writes wins notes. It never posts, sends, or publishes anything.

## Step 0 - Load the profile

Job-specific values (sources, levels, company framework) live in a companion profile, not here.

1. Use the first that exists: a profile file the user names; a listed `wins-local` skill (invoke
   it); `~/.claude/skills/wins-local/SKILL.md`. A named profile always wins over an installed one.
2. The profile is the first fenced `yaml` block under `## Profile`. Field reference:
   `references/profile-template.md`.
3. A relative `vault` resolves against the directory holding the profile file.
4. Required: `owner.name`, `vault`, `wins_note.pattern`, at least one `sources` entry, and
   `levels.current` / `target` / `beyond`. `framework` is optional: absent or empty means none.
5. No profile, or a required field missing: stop. Offer to build a `wins-local` companion skill from
   the template, asking the user for each field. Write nothing else. Never guess profile values.

## Usage

| Command | Does |
|---|---|
| `/wins` or `/wins weekly` | Harvest from the latest `harvested_through` to today |
| `/wins backfill <from> <to>` | Harvest a past range (`YYYY-MM-DD`) |
| `/wins packet <period>` | Review / promo rollup |
| `/wins resume [period]` | Resume bullets |
| `/wins share [period]` | Share-worthy wins with hooks |

`weekly` and `backfill` take `--dry-run`: show candidates, write nothing. `<period>` is `YYYY-qN`,
`YYYY-hN`, `YYYY`, or `<from> <to>`. Rollups default to the current quarter.

## What counts as a win

**Outcome** - all three:

1. **Done**: shipped, enforced, decided, unblocked, retired, measurably reduced.
2. **Material role**: the owner led it, drove the decision, or contributed (say with whom).
3. **Evidence**: at least one link - PR, ticket, doc, or the note it came from.

These also count: a review that changed an outcome (caught a risky change, blocked a bypass); a
decision the owner drove; a delivered OKR key result; a design doc once circulated for review
(approval is a later milestone).

These are not wins: attending a meeting; work in progress; a plan ("Today:" lines count only if
the same note confirms it was done); a routine review that changed nothing; a PR someone else
authored that the owner only approved or merged (check the author against `owner.github_login`).

**Scope** - ongoing responsibility rather than one outcome: the go-to person for a domain,
mentoring, setting a team's direction. Needs stronger proof: a reviewer or peer quote, or the same
pattern in 3+ notes. Count those notes over the 90 days ending at the run's end date, not only
the run's range, so a pattern seen across several weekly runs still adds up. One entry per scope
per quarter.

Long projects: one outcome entry per shipped milestone, tied together with `Project`.

## Generic ladder

Judge scope first. This ladder is the baseline for every track; a company framework refines it.

| Dimension | Junior | Mid | Senior | Staff | Principal |
|---|---|---|---|---|---|
| Scope | Well-defined tasks | A feature or workstream end to end | A program or system area; defines how it is done | A domain or several teams; takes on problems nobody assigned | Org- or company-wide |
| Ambiguity | Given the how | Given the what | Given the problem | Finds the problem | Sets the agenda |
| Influence | Own work | Immediate team | Team + adjacent partners | Across teams and their leaders | Execs, outside the company |
| Multiplying others | Learning | Helps peers | Mentors; raises the bar via reviews, playbooks, paved paths | Grows seniors; sets standards other teams adopt | Shapes the discipline |
| Risk and business judgment | Follows guidance | Frames risk in business terms | Trades security or quality against delivery speed explicitly | Shapes roadmap trade-offs with leaders | Sets risk appetite |
| Direction | - | - | Contributes to the roadmap | Sets 6-12 month direction for an area | Multi-year strategy |

## Levels

- `at` - matches `levels.current`. Kept, not bar-raiser evidence.
- `target` - matches `levels.target`. The promo case.
- `beyond` - matches `levels.beyond` or higher. Bar-raiser evidence.

Judge against the ladder first, then `framework` if the profile has one. A `target` or `beyond`
tag names the ladder level and the dimension it matches. Add `Framework <level>: "<phrase>"` only
when the profile has a framework and a phrase fits; when the two disagree, say so in one line. With
no framework, the Level line never mentions one. If nothing supports `target`, it is `at`.

## Flags

- `review` - every confirmed win.
- `resume` - the outcome makes sense outside the company and has a concrete result.
- `share` - any one of: tagged `beyond` (past `levels.target`, not just at it); moves the practice
  forward (a pattern most teams do not have yet); made a known-hard thing routine ("everyone thinks
  X is painful; here's how"). Gets a hook: the sentence that would open a talk or post.

## Entry format

Every entry has exactly this shape. Optional bullets are left out, not left empty.

```markdown
### YYYY-MM-DD - <title>
- **Kind:** outcome
- **Outcome:** <what changed, with numbers when the notes have them>
- **Why it mattered:** <risk or business impact>
- **Role:** led | drove decision | contributed, with <who>
- **Project:** <name>                          (optional)
- **Dimension:** <ladder dimension(s)>
- **Level:** at|target|beyond (<ladder level>) - <why>. Framework <level>: "<phrase>"   (framework part only when the profile has one)
- **Evidence:** <links, and every note it came from>
- **Receipts:** <verbatim quote> - <who>, <date>   (optional)
- **Resume:** <one generic line>                (only with the resume flag)
- **Share:** "<hook>"                           (only with the share flag)
- **Flags:** review[, resume][, share]
```

Scope entries use `### YYYY-MM-DD - Scope: <area>` and `- **Kind:** scope`; the date is the latest
evidence date.

**Resume and Share lines** contain no term from `internal_only` (compare case-insensitively, term
by term, before writing), no people's names, and no internal system or repo names. Write the
generic version: "a vendor", "an audit", "a GitHub org".

## Wins note

One note per quarter, named by `wins_note.pattern` (`{YYYY}` year, `{Q}` quarter 1-4), at the vault
root:

```markdown
---
id: <filename slug>
aliases: []
tags: <wins_note.tags>
summary: Wins for YYYY QN
period: YYYY-qN
harvested_through: YYYY-MM-DD
sources: [<source kinds read>]
---

# Wins - YYYY QN

## Wins

<entries in date order>
```

Placement:

- An outcome goes in the quarter of the date it happened: the note's date, or a date the note
  states. A scope entry goes in the quarter of its latest evidence.
- Create a missing quarter note with the shape above.
- One win reported in several notes (a daily and a weekly, two backfill months, two runs) is one
  entry with every source in `Evidence`.
- **Duplicate**: same `Kind` and the same PR, ticket, or doc link, or the same `Project` +
  milestone, as an existing entry or another candidate. Links to source notes alone never make two
  wins duplicates.
- A duplicate of an existing entry is listed as "Already recorded" at confirm. Its new source notes
  and quotes are added to that entry's `Evidence` and `Receipts` after confirm.
- A scope that already has an entry this quarter is updated in place, after confirm.
- Those two are the only edits to an existing entry; everything else is append-only.
- Every note a run writes to gets `harvested_through` set to the run's end date. A run with no
  confirmed candidates writes nothing.

## Harvest: weekly and backfill

1. **Range.** `weekly`: the day after the latest `harvested_through` across existing wins notes,
   to yesterday (today's notes are still being written). No wins note yet: stop and suggest
   `backfill`. `backfill`: the given range.
2. **Read sources.** For each `sources` entry, rank 1 first, glob inside `vault` and read the
   listed sections (`sections: []` means the whole note) of every note in range:
   - A note with frontmatter `week_of` covers that week (7 days). It is in range when its week
     ends inside the range, whatever its filename date; a week that ends after the range waits for
     a later run. Date its wins by the dates it states, else by a daily note reporting the same
     win, else the week's last day.
   - Otherwise a note is dated by its filename date, else frontmatter `date`.
   - A note with none of these is **undated** (reviews, OKR notes): read it when the period it
     names in its title, aliases, or summary (e.g. "Q3 2026") overlaps the range, and use it only
     for `Receipts` quotes and delivered key results on wins found in dated notes.
3. **Backfills spanning more than one calendar month**: spawn one subagent per month in a single
   message, in the foreground, and wait for every one before step 4. Each brief gives the path of
   this `SKILL.md`, the profile path, the month's date range, and "read only, write nothing". Each
   returns candidates in the entry format, the source notes behind each, and any scope signals
   still below the 3-note threshold so the main pass can combine them across months.
4. **Read existing wins notes** for every quarter a candidate falls in, and every quarter the range
   touches.
5. **Draft candidates** in the entry format. Apply What counts as a win, Levels, Flags, and the
   Resume/Share rule. Merge duplicates.
6. **Confirm.** Show a numbered list: each candidate in full and the note it goes to; then
   "Already recorded" with the evidence each would add; then "Not wins" with one reason each. The
   user confirms, edits, or drops. `--dry-run` stops here.
7. **Write** confirmed entries (append; update a scope entry; add evidence to an already-recorded
   one), set `harvested_through`, and merge new kinds into `sources` on each note written.
8. **Sync.** After creating a note, run `obsidian-moc-sync --write` from the vault root. Command not
   found: say so and skip.
9. **Report** entries added per note, and any ladder dimension with no `target` evidence yet this
   quarter.

## Rollups: packet, resume, share

Read the wins notes for the period only. Never re-harvest. Draft in chat; save to a note only when
asked. Every resume bullet and external-safe share line, including merged bullets and `Project`
names, follows the Resume/Share rule.

- **packet**: scope entries first, then outcomes grouped by ladder dimension (and framework
  competency when present), `beyond` and `target` first, receipts inline, delivered key results
  listed. End with **Gaps**: dimensions with no `target` evidence, plus the profile's `focus` areas
  and how much evidence each has.
- **resume**: `resume`-flagged entries, strongest first (`beyond`, `target`, `at`). One line each:
  verb, what, result. Merge milestones of one project into one bullet.
- **share**: `share`-flagged entries, two lists. **Internal**: hook plus one line of context.
  **External-safe**: the hook and a pattern-level summary rewritten under the Resume/Share rule,
  each ending with "Needs sign-off before publishing."

## Guards

- Write only after the user confirms. Never post, send, or publish.
- Plain dash, never an em dash. Absolute dates. Follow the vault's own `AGENTS.md` when it has one.
- A wins note over ~400 lines: propose a split by period. Never split unprompted.
- Never claim more than the evidence shows. When unsure between two levels, pick the lower.

## Common mistakes

| Mistake | Fix |
|---|---|
| Grouping wins by theme | One `###` entry per win, in date order, in the entry format |
| A win per source note | One entry; every source in `Evidence` |
| Mentoring split across quarters | One scope entry, in the quarter of its latest evidence |
| Logging attendance or plans | Not wins; list them under "Not wins" at confirm |
| Counting a merged PR someone else wrote | Not a win unless the review changed the outcome |
| A customer or vendor name in a Resume line | Rewrite generically; check `internal_only` term by term |
| `harvested_through` bumped by an empty run | Empty run writes nothing |
