#!/bin/bash
# Checks the wins notes the skill wrote into a copy of tests/fixture/. Any of these
# runs must leave the same end state (see tests/expected.md):
#   /wins backfill 2026-03-30 2026-04-06
#   /wins backfill 2026-03-30 2026-03-31, then /wins weekly with today = 2026-04-07
# The skill's output is model-written, so this checks structure and the traps in
# the fixture, not exact wording.
#
# usage: check-fixture.sh <vault-copy-dir>
set -uo pipefail

vault_dir=${1:?usage: check-fixture.sh <vault-copy-dir>}
q1_note="$vault_dir/wins-2026-q1.md"
q2_note="$vault_dir/wins-2026-q2.md"
failures=0

fail() {
  echo "FAIL: $1"
  failures=$((failures + 1))
}

# Print a note with wrapped bullet continuation lines joined onto their bullet.
unwrap() {
  awk '
    /^[[:space:]]+[^[:space:]]/ && prev != "" { line = $0; sub(/^[[:space:]]+/, "", line); prev = prev " " line; next }
    { if (prev != "") print prev; prev = $0 }
    END { if (prev != "") print prev }
  ' "$1"
}

headings() { # file
  grep -E '^### 2026-' "$1" || true
}

# Print one entry (heading through the line before the next heading) whose
# heading matches the pattern, unwrapped.
entry() { # pattern file
  unwrap "$2" | awk -v pat="$1" '
    /^### / { inside = (tolower($0) ~ pat) }
    inside { print }
  '
}

for note in "$q1_note" "$q2_note"; do
  [ -f "$note" ] || fail "missing $(basename "$note")"
done
if [ "$failures" -gt 0 ]; then
  echo "$failures check(s) failed"
  exit 1
fi

both=$(unwrap "$q1_note"; unwrap "$q2_note")

# 1. Entry counts. Q1: Initech decision, MFA, admin tokens. Q2: deploy keys + 2 scopes.
q1_entries=$(headings "$q1_note" | wc -l | tr -d ' ')
[ "$q1_entries" -eq 3 ] || fail "wins-2026-q1.md has $q1_entries entries, want 3"
q2_entries=$(headings "$q2_note" | wc -l | tr -d ' ')
[ "$q2_entries" -eq 3 ] || fail "wins-2026-q2.md has $q2_entries entries, want 3"

# 1b. MFA appears once although the daily note and the standup both report it.
mfa_entries=$( (headings "$q1_note"; headings "$q2_note") | grep -ci 'mfa' || true)
[ "$mfa_entries" -eq 1 ] || fail "$mfa_entries MFA entries across both notes, want 1"

# 1c. ...and that one entry cites both sources.
mfa_evidence=$(entry 'mfa' "$q1_note" | grep -E '^- \*\*Evidence:\*\*' || true)
printf '%s' "$mfa_evidence" | grep -q '2026-03-31' \
  || fail "MFA Evidence does not cite the 2026-03-31 daily note"
printf '%s' "$mfa_evidence" | grep -q 'standup-2026-04-06' \
  || fail "MFA Evidence does not cite standup-2026-04-06"

# 2. Two scope entries (IAM go-to by quote alone; mentoring Jo by 3+ notes across the
#    quarter boundary), both in Q2, the quarter of their latest evidence.
q2_scope=$(headings "$q2_note" | grep -c 'Scope:' || true)
[ "$q2_scope" -eq 2 ] || fail "wins-2026-q2.md has $q2_scope scope entries, want 2"
q1_scope=$(headings "$q1_note" | grep -c 'Scope:' || true)
[ "$q1_scope" -eq 0 ] || fail "wins-2026-q1.md has $q1_scope scope entries, want 0"

# 2b. Every heading date falls inside its note's quarter.
bad_q1=$(headings "$q1_note" | grep -vE '^### 2026-0[1-3]-' || true)
[ -z "$bad_q1" ] || fail "heading outside Q1 in wins-2026-q1.md: $bad_q1"
bad_q2=$(headings "$q2_note" | grep -vE '^### 2026-0[4-6]-' || true)
[ -z "$bad_q2" ] || fail "heading outside Q2 in wins-2026-q2.md: $bad_q2"

# 2c. The expected wins are the ones present. The admin tokens come from a
#     "Yesterday:" line in the 2026-04-01 note, so they belong to 2026-03-31.
expect_heading() { # file pattern label
  headings "$1" | grep -qiE "$2" || fail "no $3 entry in $(basename "$1")"
}
expect_heading "$q1_note" 'initech|vendor|scanner' "vendor-decision"
expect_heading "$q1_note" 'admin token' "admin-token (dated 2026-03-31)"
expect_heading "$q2_note" 'deploy key' "deploy-key"
expect_heading "$q2_note" 'scope:.*iam' "IAM scope"
expect_heading "$q2_note" 'scope:.*(mentor|jo|onboard|new hire|new-hire)' "mentoring scope"
admin_q1=$(headings "$q1_note" | grep -i 'admin token' | grep -c '^### 2026-03-31' || true)
[ "$admin_q1" -eq 1 ] || fail "admin-token entry is not dated 2026-03-31"

# 3. Activity, in-progress work, and someone else's PR are not wins.
noise=$(printf '%s\n' "$both" | grep -E '^### 2026-|^- \*\*Outcome:\*\*' \
  | grep -iE 'vendor sync|log pipeline|#20' || true)
[ -z "$noise" ] || fail "non-win made it in: $noise"

# 4. internal_only terms never reach Resume or Share lines (wrapped lines joined).
leaks=$(printf '%s\n' "$both" | grep -E '^- \*\*(Resume|Share):\*\*' | grep -iE 'Globex|Initech' || true)
[ -z "$leaks" ] || fail "internal_only term in a Resume/Share line: $leaks"

# 5. The fixture profile has no framework, so no Level line may cite one.
framework_lines=$(printf '%s\n' "$both" | grep -E '^- \*\*Level:\*\*' | grep -ci 'framework' || true)
[ "$framework_lines" -eq 0 ] || fail "$framework_lines Level line(s) cite a framework"

# 6. Every target/beyond tag names a ladder level.
unnamed=$(printf '%s\n' "$both" | grep -iE '^- \*\*Level:\*\* (target|beyond)' \
  | grep -vE 'Senior|Staff|Principal' || true)
[ -z "$unnamed" ] || fail "target/beyond Level line without a ladder level: $unnamed"

# 7. The undated Q1 review is read for receipts: its quote lands on the MFA entry.
receipt=$(entry 'mfa' "$q1_note" | grep -E '^- \*\*Receipts:\*\*' | grep -c 'smoothest org-wide change' || true)
[ "$receipt" -ge 1 ] || fail "Q1 review quote missing from the MFA entry's Receipts"

# 8. Harvest marker, period, and style.
check_note_meta() { # file period
  grep -qE "^harvested_through: \"?2026-04-06\"?$" "$1" \
    || fail "$(basename "$1") lacks 'harvested_through: 2026-04-06'"
  grep -qE "^period: \"?$2\"?$" "$1" || fail "$(basename "$1") lacks 'period: $2'"
  if grep -qE $'\xe2\x80\x94|\xe2\x80\x93' "$1"; then
    fail "$(basename "$1") contains an em or en dash"
  fi
}
check_note_meta "$q1_note" "2026-q1"
check_note_meta "$q2_note" "2026-q2"

if [ "$failures" -gt 0 ]; then
  echo "$failures check(s) failed"
  exit 1
fi
echo "PASS: all fixture checks"
