---
name: close-session
description: Use when the user says "close session", "session closer", "close the session", "wrap up the session", or "end of session" on the Herculex repo. Records the session in .planning/STATE.md (and ROADMAP/phase files when they changed), writes one standalone zero-context prompt per open task for the next chat, makes sure every finished task is merged to master and both working copies are in sync, then pushes the close-out to master.
---

# Close Session (Herculex)

Turn everything learned this session into state the **next chat instance can act
on with zero context**. That instance does not have this conversation. Anything
that lives only in the transcript is lost, and this skill is what survives.

**End goal:** the founder opens a new chat, pastes one prompt, and work resumes
with full evidence and exact locations.

Adapted from Tremble's `close-session` (2026-12-01). Herculex differs in where
state lives (`.planning/` with GSD, not `tasks/`), in having no git hooks or CI,
and in having two working copies.

---

## Non-negotiables

1. **Every location is re-verified at close time, never recalled.** Line numbers
   drift with every commit made this session. `grep -n` each anchor immediately
   before writing it into a prompt. A prompt that sends the next instance to the
   wrong line is worse than one with no line at all.
2. **Never claim verification that did not happen.** Herculex has no CI and no
   pre-commit hook, so "tests pass" means the command ran in this session and you
   read its output. Device verification is true only if it ran on the device in
   this session or the founder said so. Anything unproven is labelled **OWED**,
   with the exact check named.
3. **A task is finished only when it is merged to `master`.** Check with
   `git merge-base --is-ancestor <sha> origin/master`. A pushed branch, or an
   open PR nobody asked to keep open, is an unfinished task, not a question for
   the founder. Exception: a PR waiting on something only the founder can do
   (a device test, a console setting) stays open, listed under **Blocked**.
4. **Do not invent next-session tasks.** Every prompt traces to something real:
   an open blocker, an OWED verification, an explicit founder ask, or a gap
   found this session. No speculative cleanup.
5. **Founder decisions are recorded as decisions**, not reopened as caveats.
6. **Coordinate with the live tracks.** `.planning/ROADMAP.md` (GSD, milestone
   v2.0) and `docs/ui-rework/ROADMAP.md` own parts of the tree. Record work
   against the phase it belongs to. Do not renumber or reorder phases.

---

## Phase 0: Gather evidence before writing a word

Run these and read the output. Do not write from memory.

```bash
git fetch origin
git log --oneline origin/master..HEAD     # what this branch added
git log --oneline -15                     # recent history
git status --short                        # uncommitted work
gh pr list --state open --json number,title,headRefName,author
```

Then establish, in writing, for this session:
- What **shipped**: commit SHAs, and whether each is on `origin/master`.
- What is **verified**, by which command, with its actual result.
- What is **OWED**: built but unproven.
- What is **blocked or deferred**, and whose decision or action it waits on.

If work is uncommitted, commit it before closing. A close-out over a dirty tree
misstates where the project stands.

### Verification commands (Herculex specifics)

Herculex is built with **Flutter 3.44** from `~/flutter-3.44`. `~/flutter` is
3.41.4 for Tremble and fails on this code. Never "fix" that by downgrading API
calls.

```bash
F=~/flutter-3.44/bin/flutter; L=$(mktemp -d)
$F analyze > $L/an.log 2>&1; grep -cE '^ *error' $L/an.log   # exits 1 on warnings too: count errors
$F test > $L/t.log 2>&1; echo $?; tr '\r' '\n' < $L/t.log | grep -E '^[0-9:]+ \+[0-9]+' | tail -1
~/flutter-3.44/bin/dart run tool/check_structure.dart         # compare against the last recorded baseline
```

Never run `dart format` over all of `lib/` or `test/`. The repo has
pre-existing format drift in dozens of files, and a repo-wide format drags
them into your commit (and can push a file over the 600-line limit). Format
only the files you touched.

`flutter test` rewrites `outputs/labs-*.png` and `outputs/labs-qa-report.pdf`.
Restore them (`git restore outputs/`) unless the session changed the Labs
report on purpose.

---

## Phase 1: Update the record

Touch every file the session actually affected.

| File | Update when | What goes in |
|---|---|---|
| `.planning/STATE.md` | **Always** | New `## Session update — YYYY-MM-DD (<what>)` block **at the top**, under the front matter, matching the existing blocks: what was completed per commit, verification with real numbers (tests passed/skipped, analyze errors, check_structure count), decisions, what is OWED or blocked. Update `last_updated` in the front matter. |
| `.planning/ROADMAP.md` | A phase or plan changed status | Status only. Execution order is not numeric, so leave the order note alone. |
| `.planning/phases/NN-*/` | A GSD plan was executed | Its `NN-MM-SUMMARY.md` with what shipped and how it was verified. |
| `.planning/REQUIREMENTS.md` | A requirement was met, or found not met | Tick or untick it, with the reason in STATE.md. |
| `CLAUDE.md` | A **repo-wide** trap was found that the next instance would hit (build, tooling, schema) | One short entry in *Gotchas* or *Conventions*. Not session history. |
| `docs/…` | A design or analysis document changed meaning | Keep it true. Don't append session logs to docs. |
| Supabase migrations | A `supabase/migrations/*.sql` was written | Whether it is **applied** (`supabase migration list`) or OWED, in STATE.md. |

Claude-specific knowledge (how to work with this founder, machine quirks) goes in
Claude's memory, not in the repo.

---

## Phase 2: Write the next-session prompts

**File:** `.planning/sessions/YYYY-MM-DD-NEXT-PROMPTS.md`

**One prompt per task, one task per chat instance.** Do not bundle. Each prompt
must work when pasted into a fresh instance that knows nothing.

Open the file with an execution-order block and any ordering constraint that
matters: what must land first, and what breaks if it doesn't.

### Every prompt carries all six

| Element | Means | Fails when |
|---|---|---|
| **GOAL** | What "done" looks like, in one observable sentence | "improve X": not checkable |
| **EVIDENCE** | How this was found: log line, screenshot, crash report, failing test, traced code path | "we think": the next instance can't confirm the premise |
| **LOC** | Exact `path/to/file.dart:123` anchors, re-verified this session | A path with no line, or a line that has drifted |
| **WHY** | What breaks if it stays, or what it unblocks | The next instance de-scopes it as cosmetic |
| **HOW** | The approach, plus the traps: what looks right but isn't | The instance rediscovers a dead end already ruled out |
| **VERIFICATION** | The exact command, and what output counts as a pass | "make sure it works" |

Also state in each prompt:
- **Scope fence:** "Do ONLY this task. Stop after it is merged."
- **Risk level**, and whether founder approval is already given (with the date)
  or still required. Auth, Supabase RLS, migrations, Edge Functions, secrets,
  `Info.plist`, entitlements and `AndroidManifest.xml` are HIGH.
- **Known-dead hypotheses** from this session, so they aren't re-run.
- On failure, use `superpowers:systematic-debugging`; don't guess and patch.

### Prompt template

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex (edit here)
iOS builds: ~/AMSSolutions/Herculex-ios (APFS clone; the exFAT SSD cannot build iOS)
Flutter: ~/flutter-3.44/bin/flutter
Branch: <branch or master>
Phase/plan: <GSD phase-plan id, or "none">

GOAL
<one sentence, observable>

EVIDENCE — how this was found
<the actual log line / founder report / crash report / traced path / failing
 assertion, and the session date>

LOC — where to fix
- path/to/file.dart:LINE — <what is there now>
- path/to/other.dart:LINE — <what depends on it>

WHY
<what stays broken otherwise; who it affects>

HOW
<approach; then the traps: what looks correct but is not, and what this
 session already ruled out>

VERIFICATION
<exact commands and the output that counts as passing>

RULES
- Do ONLY this task. Stop after it is merged to master.
- Risk: <LOW/MEDIUM/HIGH>. Founder approval: <GIVEN YYYY-MM-DD | REQUIRED before code>.
- On failure use superpowers:systematic-debugging; don't guess-and-patch.

Report at the end: files changed, verification output, commit SHA, deviations.
```

---

## Phase 3: Commit, push, and sync both copies

There is no pre-commit hook and `master` has no branch protection, so the
close-out goes straight to `master`. Feature work still goes through a branch.

```bash
git add .planning/ CLAUDE.md docs/
git commit -F - <<'EOF'
docs(planning): session close-out YYYY-MM-DD — <one-line summary>

<what was recorded and why it matters to the next instance>
EOF
git push origin master
```

Conventional commits are required. No `Co-Authored-By` line: attribution is
off for this founder.

Keep `git commit` in a command of its own. A Claude Code PreToolUse hook
rejects any command line that contains `git commit` together with anything
that looks like `-n…` (it guards `--no-verify`), including `find -name` and
`git merge --no-ff`.

Then bring **both** working copies to the same commit, because the next session
may open either one:

```bash
# SSD (exFAT): macOS litters .git with ._ files that break git reads
cd /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex
find .git -name '._*' -delete && git pull --ff-only
# Mac build copy
cd ~/AMSSolutions/Herculex-ios && git checkout master && git pull --ff-only
```

Both must print the same `git rev-parse --short HEAD`, with `git status --short`
empty. If either has uncommitted work you did not make, stop and ask. Don't
discard it.

---

## Phase 4: Report to the founder

Short. Don't re-narrate the session.

1. **Shipped:** commits, and what each does.
2. **Verified vs OWED:** separated, with the exact outstanding check named.
3. **Blocked/deferred:** and whose call or action it waits on (console settings,
   device tests and App Store steps are the founder's).
4. **Next session:** the prompt file path and the ordered task list, one line of
   reason each.
5. **Anything intentionally not done:** say so rather than leaving it silent.

---

## Failure modes this skill exists to prevent

- **A prompt with no evidence.** The next instance can't tell a real defect from
  a guess, so it re-investigates from zero.
- **Stale line numbers.** Anchors written from memory after a session of commits.
- **Silent scope loss.** Work deferred mid-session, never written down, gone.
- **A close-out over uncommitted or unpushed work**, or with the SSD and the Mac
  copy on different commits.
- **Wrong toolchain.** Verifying with `~/flutter` (3.41.4) and "fixing" the
  resulting errors by downgrading Flutter 3.44 API calls.
- **Re-litigating a settled founder decision** in the handoff instead of
  recording it.
