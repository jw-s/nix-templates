# 0003. Make `/design` interactive and research-backed

Status: accepted · Date: 2026-11-22 · Plan:
[0003](../plans/0003-interactive-design-skill.md) · Relates to: Refines 0001

## Problem

`.claude/skills/design/SKILL.md` gathers context once — `ARCHITECTURE.md`,
`CLAUDE.md`, the touched scripts — then asks "at most three questions" as one
upfront batch before any answer comes back, and step 3 goes straight from
that batch to drafting the Decision section from whatever the agent already
knew going in. Nothing looks outside this repo for how the same class of
problem is usually solved elsewhere.

For a rough, one-sentence idea this shows up two ways: the three questions in
the batch can only be guesses at what's unclear, since the first answer isn't
in yet when the second and third are written; and "Rejected alternatives"
only ever reflects what the agent already knew coming in, never what the
wider ecosystem actually tried and discarded. The skill has no step that
deliberately builds outside context before the Decision is locked in, and no
section to record what that outside context was.

## Decision

Split today's step 2 into three parts, run in order, inside
`.claude/skills/design/SKILL.md`:

1. **Build context** (unchanged) — `ARCHITECTURE.md`, `CLAUDE.md`, the
   touched scripts.
2. **Hone in via real dialogue** — ask one question at a time, let the
   answer shape the next question, and keep going only while a question
   would still move the design. This replaces the fixed "ask at most three
   questions" batch; there is no upper bound on rounds, only the same test
   the current skill already applies per-question ("only where the answer
   changes the design, not the implementation").
3. **Judge, then maybe research** — before step 3 drafts the Decision
   section, state in one sentence whether the problem is one other projects
   commonly face (a format choice, a sync/merge strategy, a CLI UX pattern)
   or narrow and internal-only (a hook's own skip condition, a repo-specific
   grep quirk). Only the former triggers a `WebSearch`/`WebFetch` pass. The
   judgment itself is always stated to the user, including when it says
   "skipping research, because —".

Step 3's record template gains an optional **Prior art** section, placed
after Decision, present only when step 2's research ran: what was found, and
whether the record followed or departed from it.

The one entry point this pins down: `.claude/skills/design/SKILL.md`'s step
2 → step 2.5 → step 3 sequence, and its `allowed-tools` frontmatter line,
which gains `WebSearch` and `WebFetch` — the first skill in this repo to
declare either; today it declares only `Bash(cat *) Bash(sed *) Bash(echo *)`.

## Invariants

- **INV-1** WHEN `/design`'s questioning step runs, the skill SHALL instruct
  asking one question at a time, continuing only while a further answer
  would still change the design, with no fixed upper bound on the number of
  rounds. (Inspection)
- **INV-2** WHERE the problem is judged to be one other projects commonly
  face, the skill SHALL instruct a research pass before step 3 drafts the
  Decision section. (Inspection)
- **INV-3** IF the problem is judged narrow or internal-only THEN the skill
  SHALL instruct skipping the research pass. (Inspection)
- **INV-4** The skill SHALL instruct stating its research-or-skip judgment
  to the user in one sentence on every run, regardless of which way INV-2 or
  INV-3 decided. (Inspection)
- **INV-5** WHEN INV-2's research pass runs, the resulting record SHALL
  carry a Prior art section naming what was found and whether the record
  followed or departed from it. (Inspection)
- **INV-6** WHEN a record's drafting both ran more than one round of
  questioning under INV-1 and triggered research under INV-2, the finished
  file SHALL show evidence of both on the same page — a Problem/Decision
  shaped by later-round answers, a stated judgment per INV-4, and a Prior
  art section satisfying INV-5 — demonstrated end to end in one real
  `/design` run. (Demonstration, composes INV-1, INV-2, INV-4, INV-5)

## Rejected alternatives

**Keep the fixed "ask at most three questions" batch, just sharpen the three
by front-loading more context first.** A rough one-sentence idea usually
can't be honed to the *right* three questions before any answer is in — the
second question routinely depends on the first answer. Asking a sharper
batch blind still reverts to guessing, which is the complaint driving this
record.

**Always run industry research, regardless of whether the problem is
internal-only.** Most of this repo's own decisions are about its own hooks,
fixture layout, or a repo-specific grep quirk that no other project shares.
Paying a `WebSearch` round trip on those finds nothing relevant and trains
the agent to paste in loosely-relevant results just to justify the step —
worse than an honest skip.

**Run research but don't persist it in the record; let it only flavor the
prose.** `docs/design/README.md`'s Conventions section already calls out
Rejected alternatives as the section that "earns its keep" by writing down
why something lost. Prior art that isn't written down vanishes the moment
the conversation does, and the next session either re-derives it from
scratch or re-runs the same search.

**Dispatch an always-on research subagent automatically, rather than an
inline step in the main `/design` conversation.** No skill in this repo
dispatches an agent of its own today — only `/harden` and `/build` do, for
review and worktree execution, both of which are one-shot and don't need
back-and-forth. Making research async here would decouple it from the
dialogue in step 2, which is the opposite of what "interactive" is meant to
buy: the questions and the research should inform each other in the same
conversation.

**Use Claude Code's built-in plan-mode review (`EnterPlanMode`/`ExitPlanMode`)
for the user to approve or decline the record.** Verified against both
tools' own documentation and rejected: `ExitPlanMode` explicitly says not to
use it for research-gathering tasks — only for "planning the implementation
steps of a task that requires writing code" — and `/design` is the former,
never the latter. It also reads its content from a session-managed plan
file, not an arbitrary target, so it cannot write `docs/design/NNNN-*.md`
directly; the record would have to be duplicated into two artifacts.
Approval through it is wired to unlock implementation next in the same flow,
which is exactly the boundary `/design`'s step 5 ("do not write code and do
not write the plan") and 0001's `/design` → `/plan` → `/build` separation
both depend on. `EnterPlanMode` compounds this: it requires the user to
consent to switching the whole session's permission mode, a far bigger lever
than approving one record. The record's `Status` field in
`docs/design/README.md` (`proposed` → `accepted`), agreed in conversation,
stays the approval mechanism — unchanged from how 0001 and 0002 already work.

## Consequences

- `.claude/skills/design/SKILL.md`'s `allowed-tools` line grows to include
  `WebSearch`/`WebFetch`. A contributor auditing what a skill can reach now
  needs to know `/design` can make outbound network calls on a non-trivial
  decision, where before it was confined to reading the local tree.
- `templates/go/.claude/skills/design/SKILL.md` is a separate, independent
  file per `CLAUDE.md`'s scope note and is untouched by this record. The same
  improvement there, if wanted, is its own decision inside `templates/go`.
- `docs/design/README.md`'s Conventions section documents the record
  template; it needs a line noting the Prior art section is optional,
  present only when research ran, so `invariant-auditor` and any future
  tooling that enumerates expected headings doesn't treat it as always
  required.
- Dropping the fixed question cap means a `/design` conversation can run
  longer before a file gets written. Acceptable today because `/design` is
  only ever invoked interactively — there is no autonomous/background
  trigger for it — but worth revisiting if that changes.
- No fixture suite can exercise INV-1 through INV-6 mechanically:
  `.claude/skills/*/SKILL.md` is a prompt, not a program, the same honesty
  [0001](0001-dogfood-the-harness.md) already states about `redgreen.sh`
  having no equivalent at the repo root. These stay Inspection and
  Demonstration, checked by `invariant-auditor` and by actually running
  `/design` again, not by `make check`.
