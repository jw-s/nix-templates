# 0005. Adopt OpenSpec as `templates/go`'s spec format, keep our own test-first executor

Status: accepted · Date: 2026-12-14 · Plan: [0005](../plans/0005-openspec-with-owned-executor.md) · Relates to: 0001, 0003

## Problem

`templates/go` records each change as an immutable decision record
(`docs/design/NNNN`) plus a plan (`docs/plans/NNNN`). Nothing records what the
system does *now*. acme-whatsapp has 19 records, and its current outbox
behaviour can only be understood by replaying 0012 → 0013 → 0014 → 0015. Its
plans have started merging records (`0014-send-body-and-marksent-by-id`) to
cope. `/plan` reads one record at a time. The format is also ours alone:
none of the ~15 teams this template is meant to serve could pick it up from
public docs.

The execution side works and is rare elsewhere. `/build` gives each task a
fresh `task-executor` in its own worktree with only that task's context, and
`make redgreen` mechanically proves the test came first. It has one hole: its
own worked example accepts `red (build)`, a compile failure, as "red", which
proves nothing about behaviour.

## Decision

For a stamped project:

1. **Spec format: stock OpenSpec.** The CLI is pinned through
   `templates/go/flake.nix` (from nixpkgs if packaged, else
   `buildNpmPackage`) and available only in the dev shell. Layout, schema and
   the `propose`/`explore`/`archive` commands are all stock. `openspec/specs/`
   is the current truth; `openspec/changes/<id>/` holds one change.
   `docs/design/NNNN`, `docs/plans/`, `/design` and `/plan` are removed.
   `ARCHITECTURE.md` and `arch-check.sh` stay, because OpenSpec has no
   whole-system view.
2. **Gate:** `make check` additionally runs `openspec validate --all --strict`.
3. **Executor: ours, replacing `openspec apply`.** The unit of work is one
   top-level `## N.` group of a change's `tasks.md`, never a `1.1` checkbox.
   One unit is one fresh agent given that group plus the requirements it
   names. A fresh read-only reviewer then gives a structured verdict, not
   free-form opinion: for each scenario the group names, the covering test
   (or "none"); whether any existing test was weakened or deleted; whether
   anything outside the group was touched. Its model is set in its agent
   file (`model:`), defaulting to a different Claude model from the
   implementer's, to reduce blind spots the two would share.

   *Amended after `/harden`:* "replacing" means `apply` is not used, not
   that it is removed. `openspec init` writes `/opsx:apply` and the
   `openspec-apply-change` skill, and the template ships them exactly as
   written, because the template's rule is that OpenSpec-generated files are
   never hand-edited (they would fork from the CLI and collide on the next
   rebase). `templates/go/CLAUDE.md` and `/build` say apply is not used. The
   residual risk is that the stock skill's description can trigger on
   "implement tasks" and bypass `tick.sh`; it is accepted rather than patched,
   for the same no-hand-edits reason.
4. **Stub-first TDD, backed by a mechanical check.** The unit first commits
   `red: <group>`: a compiling stub plus the failing test. It then
   implements, runs `make redgreen` against that commit (which removes only
   the implementation, so the test compiles and fails on its assertion:
   `red (assertion)`), passes `make check`, commits, ticks the group and
   exits. The habit is not trusted. If red comes out as `red (build)`
   instead, because the stub step was skipped, the unit must also run
   `make mutate` scoped to the group's changed code and may not tick the
   group while any mutant survives. `redgreen.sh` itself is unchanged.
5. **Two drivers, one unit.** `/build <change>` drives units interactively.
   Groups run one after another by default, and in parallel (at most 4) only
   when their touched-file sets do not overlap. `scripts/ralph.sh <change>`
   is the unattended Ralph loop: it repeats one unit per `claude -p` call
   until no unchecked group remains, `make check` goes red, or the iteration
   cap is hit.

**The entry point that pins this down:**

```
claude -p "/build <change> --group <N>"   # exit 0 = group ticked + committed; non-zero = untouched tasks.md
```

`/build` without `--group` and `ralph.sh` are both loops over this call.

**Schema overlay: none by default.** Plan wave 1 re-runs acme-whatsapp's
0012 change on stock `/opsx:propose` and scores the result against the
original record: its 5 rejected alternatives, 7 invariants and 4 waves. An
overlay (proposal `## Rejected alternatives`, invariant-style requirements)
is added only for an item where stock output measurably misses what 0012
caught. The same run plants known defects to compare reviewer setups (same
model, a different Claude model, another vendor). An overlay gets a record of its own that refines this one.

## Prior art

Choosing a spec format and an agent executor is a problem other projects
commonly face. The research for it was done in the session that produced
this record.

- **Spec formats.** Spec Kit and Kiro produce a spec per feature that goes
  stale once the feature ships. BMAD is heavyweight. OpenSpec keeps a
  current-truth spec plus deltas per change and is rated "Trial" on the
  Thoughtworks Radar. *Followed.*
- **OpenSpec's `apply`** works through every task in one session, so context
  accumulates. Community skills replace it: openspec-extras (waves of
  disjoint file sets, one subagent per task, at most 4),
  openspec-implementation-loop (a fresh agent per top-level task),
  openspec-apply-parallel. *Followed: we own this layer, the way every
  serious OpenSpec user does.*
- **Ralph loops** (Huntley): one thing per loop, a fresh context each pass,
  state in files and git, each item small enough for one context window.
  Superpowers: a fresh subagent per task plus a spec review, sequential
  because parallel implementers conflict. *Followed: sequential by default,
  parallel only on disjoint files.*
- **Test-first with agents.** TDDev (arXiv 2605.17242) reports +34–48pp from
  test-first infrastructure. Thoughtworks found agents skip red, or go red
  for the wrong reason, unless the workflow checks it. *Followed, and
  tightened in item 4.*

## Invariants

- **INV-1** WHEN `openspec validate --all --strict` exits non-zero, `make
  check` SHALL exit non-zero. (Test)
- **INV-2** `templates/go` SHALL NOT ship `docs/plans/`, numbered
  `docs/design/NNNN-*.md` records, or `/design`/`/plan` skills. (Inspection)
- **INV-3** WHEN one unit runs, the executor SHALL give its agent only that
  `## N.` group and the requirements the group names, never another group's
  tasks. (Inspection)
- **INV-4** IF a unit's red is `red (build)` and `make mutate` over the
  group's changed code reports a surviving mutant, THEN the unit SHALL NOT
  tick its group. (Test)
- **INV-5** WHEN two groups' touched-file sets overlap, `/build` SHALL NOT run
  them concurrently. (Inspection)
- **INV-6** IF a unit ends with `make check` red, THEN it SHALL NOT tick its
  group in `tasks.md`, and `ralph.sh` SHALL stop with a non-zero exit.
  (Test)
- **INV-7** WHEN `ralph.sh` runs a change whose second group is `red (build)`
  with a surviving mutant, it SHALL stop at that group with the first group
  ticked and the second unticked. (Test, composes INV-4 and INV-6)
- **INV-8** `ralph.sh` SHALL stop after a fixed iteration cap even when
  unchecked groups remain. (Test)
- **INV-9** WHEN a unit reports `red (assertion)`, a commit SHALL exist in
  which the group's new test compiles and fails. (Inspection)

  *Amended after `/harden`:* the red kind that decides INV-4 SHALL be the one
  `/build` gets by re-running `make redgreen` itself against the `red:`
  commit, never the executor's reported one — otherwise an executor
  reporting `assertion` for a `build` red skips the mutation check.
  (Inspection: `build/SKILL.md` step 3)
- **INV-10** IF the reviewer's verdict for any scenario is "no covering
  test", or it reports a weakened or deleted test, THEN the unit SHALL NOT
  tick its group. (Test)

## Rejected alternatives

- **Keep decision records, add a current-state doc per capability.** This
  is the smallest change, but the two drift apart with nothing enforcing
  them, and the format stays private to us. OpenSpec already enforces the
  delta-to-spec merge and is a format teams can learn without us.
- **Stock OpenSpec end to end, including `apply`.** `apply` runs every task
  in one session (context drift), runs tests only "as needed", and
  `/opsx:verify` never blocks. That would throw away the one part of our
  harness that is rare elsewhere.
- **Adopt openspec-extras as-is.** It is closest to our executor, but it has
  no red/green evidence gate and its maintenance is unverified. It is the
  reference design; we own about a page of skill instead.
- **Our own spec CLI or archive script.** It would be one maintainer's bug
  for 15 teams, with no public docs. Pinning through `flake.lock` already
  removes the toolchain-drift worry that motivated it.
- **Require `red (assertion)` always.** For a task that adds a new
  function, removing the implementation leaves nothing for the test to
  call, so it cannot compile, and build-red is the only red possible.
  Getting assertion-red needs the stub step, which can only be encouraged,
  not enforced. A required "new-api" exemption would be declared on almost
  every task, and the rule would check nothing (`redgreen.sh:48-59`).
- **A reviewer from another vendor (Codex, Gemini) by default.** No
  controlled study shows it catches more in code review. The
  self-preference evidence is about judging text quality and is contested
  (arXiv 2610.00369), and the structured verdict already removes most room
  for preference. It would add credentials, cost and a second CLI to every
  project. Wave 1's measurement includes planted defects (an uncovered
  scenario, a weakened test), and this is revisited if another vendor
  catches clearly more of them.
- **A schema overlay up front.** It is unproven: the existing records
  *contain* rejected alternatives and invariants, but nothing yet shows they
  improved outcomes. The overlay is deferred to the wave 1 measurement.

## Consequences

- Node becomes part of every stamped project's dev shell. OpenSpec upgrades
  arrive only through `make rebase`.
- `task-executor`, `/build`, `/harden` and `invariant-auditor` must read
  `openspec/` paths. `invariant-auditor` audits requirements and scenarios
  instead of `INV-n` lines.
- `templates/go/CLAUDE.md`'s golden path changes from
  `/design → /plan → /build` to `propose → /build → archive`, which also
  needs a `welcomeText` update. The `template-reviewer` has to sign off on
  both.
- Already-stamped projects (acme-tools, acme-whatsapp) are not migrated by
  this record. The break is accepted: README's "Migrating across 0005" says
  what `make rebase` removes, and how to finish a `docs/plans` plan already
  in flight. The acme fixes that should come back into the template, and
  `.template.json`'s `rev: null`, are a separate record.
- **Overview amendment:** `ARCHITECTURE.md`'s description of `templates/go`'s
  harness changes. `/plan` puts that in the last wave.
