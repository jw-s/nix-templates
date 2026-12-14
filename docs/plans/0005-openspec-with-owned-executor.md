# Plan 0005. Adopt OpenSpec as `templates/go`'s spec format, keep our own test-first executor

Design: [0005](../design/0005-openspec-with-owned-executor.md). Every plan
links exactly one design record.

## Context

`docs/design/0005-openspec-with-owned-executor.md` makes these changes for
`templates/go`:

- It swaps the decision-record and plan pair for stock OpenSpec.
- It adds `openspec validate --all --strict` to `make check`.
- It replaces `openspec apply` with our own executor. The unit of work is one
  `## N.` group, and each unit gets a fresh agent.
- Red-first is stub-first. A `red (build)` must clear `make mutate`.
- A structured reviewer verdict gates the tick.

There are two drivers, `/build` and `scripts/ralph.sh`.

The record lives at the root, so this plan does too. Almost every file it
touches is under `templates/go/`. The fixture suites for the new shipped
scripts sit at the repo root (`test/…`), per `CLAUDE.md`: a fixture suite
inside `templates/` would ship into every stamped project.

**One implementation choice the record leaves open, made here.** INV-4, INV-6
and INV-10 are `Test`-method. As written, though, the tick decision would
live in a prompt, and no fixture can run a prompt. So the plan adds
**`templates/go/scripts/tick.sh`**, a POSIX `sh` script in the same dialect
as `redgreen.sh`. It is the only sanctioned way to tick a `## N.` group in a
change's `tasks.md`. It refuses, exiting non-zero and leaving `tasks.md`
untouched, unless all of these hold:

- `make check` is green.
- If the unit's red was `red (build)`, its `make mutate` exit was 0.
- The reviewer's verdict file reports no scenario with coverage `none` and no
  weakened or deleted test.

`/build` and `ralph.sh` both go through it. That makes INV-4, INV-6, INV-7,
INV-8 and INV-10 fixture-testable, with stub `make`, `claude` and mutate
results on `PATH`.

## Independence

- **Wave 1 is not worktree work.** It needs acme-whatsapp's tree, a live
  `/opsx:propose`, and access to models from more than one vendor. It runs
  directly in the main session, the same way 0003's Wave 2 did.
- **Waves 2–4 are disjoint by `owns:`.** Within each wave, no two tasks share
  a file.
  - The only near-miss is `.claude/` in Wave 2. Task 2.1's `openspec init`
    writes the stock opsx command and skill files, and 2.4 deletes
    `.claude/skills/{design,plan}/`. Those are different paths.
  - In Wave 4, the root `Makefile` and `test/check/run-fixtures.sh` belong to
    the same task (4.4). Adding suites to the Makefile changes what the
    `test/check` sandboxes must stub.
- **Wave 3 depends on Wave 2.** `ralph.sh`, `/build` and the reviewer's
  verdict format are all written against `tick.sh`'s interface.
- **Wave 5 is main-session work.** `/harden` dispatches its own reviewers.

## Wave 1: measure before building

- [ ] **Re-run acme-whatsapp's 0012 change through stock `/opsx:propose` and
      score the result against the original record.**
      The original has 5 rejected alternatives, 7 invariants and 4 waves.
      Score each one: caught, partially caught, or missed. Record the table
      and a per-item overlay verdict (needed or not) in this plan's Notes,
      under `### Wave 1 measurement`. If any item needs an overlay, that is a
      new record refining 0005. It is out of scope here.
      owns: this plan's Notes section
      discharges: none. This is the record's own measurement behind "Schema
      overlay: none by default".
      → Demonstration: the scored table exists and every original item has a
      verdict. Mechanical floor:
      `grep -q '^### Wave 1 measurement' docs/plans/0005-openspec-with-owned-executor.md`

- [ ] **Plant known defects and compare reviewer setups.**
      Use a copy of the re-run change and plant two defects:
      - a scenario with no covering test;
      - a weakened existing test.
      Give each of three setups the record's three-field structured verdict:
      - the same model as the implementer;
      - a different Claude model;
      - another vendor.
      Record which defects each setup caught. The default `model:` for task
      3.4 comes from this result. Per the record, if another vendor catches
      clearly more, that goes back to design.
      owns: this plan's Notes section
      discharges: none
      → Demonstration: a caught/missed table per setup per defect. Mechanical
      floor: `grep -q 'planted defect' docs/plans/0005-openspec-with-owned-executor.md`

### Evidence

_(filled in by `/build` as each task lands)_

## Wave 2: foundations

- [ ] [P] **Pin the OpenSpec CLI in `templates/go/flake.nix` and create the
      stock `openspec/` skeleton.**
      - The CLI comes from nixpkgs if it is packaged there. Otherwise use
        `buildNpmPackage`, with `npmDepsHash` resolved once, the same way
        `gomutants` is pinned.
      - Expose it in the dev shell only.
      - Run stock `openspec init` with Claude tooling inside
        `templates/go/`, and commit its output unmodified.
      owns: `templates/go/flake.nix`, `templates/go/flake.lock`,
      `templates/go/openspec/**`, and the opsx command and skill files
      `openspec init` generates under `templates/go/.claude/`
      discharges: none (Decision 1, the pinning itself)
      → In a `mktemp -d` stamped copy of `templates/go`:
      `nix develop -c openspec validate --all --strict`

- [ ] [P] **Make `templates/go/Makefile`'s `check` target also run
      `openspec validate --all --strict`, without short-circuiting
      `nix flake check`.**
      - Use the `fail=0; a || fail=1; b || fail=1; exit $fail` idiom, the
        same one the root Makefile already uses.
      - The new suite `test/template-check/run-fixtures.sh` copies the
        template Makefile into a sandbox and puts stub `openspec` and `nix`
        on `PATH`, with exit codes the fixture controls. It asserts:
        - `openspec` red means `make check` is non-zero;
        - `nix` still ran in that case;
        - both green means exit 0.
      owns: `templates/go/Makefile`, `test/template-check/**`
      discharges: INV-1 (Test)
      → `sh test/template-check/run-fixtures.sh`. First, revert the Makefile
      change and confirm the INV-1 case fails, then restore. Report both
      exits.

- [ ] [P] **Add `templates/go/scripts/tick.sh`, the only path that ticks a
      `## N.` group, and its `test/tick/` fixtures.**
      - POSIX `sh`. Use the `here=$(CDPATH= cd -- …)` idiom.
      - Inputs: the change id, the group N, the red kind (`assertion` or
        `build`), the mutate exit, and the path to the reviewer verdict
        file.
      - It runs `make check` itself rather than trusting a reported result.
      - Fixture cases, each in a `mktemp` git sandbox with a stub `make`:
        - check red: no tick, non-zero exit.
        - `build` with mutate non-zero: no tick.
        - Verdict coverage `none`: no tick.
        - Verdict reports a weakened test: no tick.
        - Verdict reports a deleted test: no tick.
        - All green: only group N's checkboxes are ticked, and no other
          group's.
      owns: `templates/go/scripts/tick.sh`, `test/tick/**`
      discharges: INV-4 (Test), INV-6 (Test, the tick half), INV-10 (Test)
      → `sh test/tick/run-fixtures.sh`. First, make `tick.sh` tick
      unconditionally and confirm the refusal cases fail, then restore.
      Report both exits.

- [ ] [P] **Remove the decision-record and plan machinery from
      `templates/go`.**
      - Delete `templates/go/docs/plans/`,
        `templates/go/docs/design/0000-example-configuration-loading.md`,
        `templates/go/docs/design/README.md`, and
        `templates/go/.claude/skills/{design,plan}/`.
      - Repoint `templates/go/docs/design/ARCHITECTURE.md`'s two links to
        `README.md` (lines 18 and 108) at `openspec/specs/`, so the
        template's own `arch-check.sh` rule 3 keeps passing.
      owns: those paths, plus `templates/go/docs/design/ARCHITECTURE.md`
      discharges: INV-2 (Inspection)
      → Inspection: nothing under `templates/go` still ships a numbered
      record, a plan, or a `/design` or `/plan` skill. Mechanical floor:
      `! git ls-files templates/go | grep -E '^templates/go/(docs/plans/|docs/design/[0-9]{4}-|\.claude/skills/(design|plan)/)'`,
      plus `(cd templates/go && sh scripts/arch-check.sh)`

### Evidence

_(filled in by `/build` as each task lands)_

## Wave 3: the executor

- [ ] [P] **Add `templates/go/scripts/ralph.sh`, the unattended loop, and its
      `test/ralph/` fixtures.**
      - POSIX `sh`.
      - It repeats `claude -p "/build <change> --group <N>"` for the first
        unchecked group.
      - It stops on three conditions:
        - no unchecked group remains (exit 0);
        - a call exits non-zero, or `make check` is red (non-zero);
        - an iteration cap, fixed in the script with an env override for
          fixtures (non-zero).
      - The fixtures put a stub `claude` on `PATH` that calls the real
        `tick.sh` against scripted outcomes. Cases:
        - check red: ralph stops non-zero and the group stays unticked.
        - A two-group change where group 1 is clean and group 2 is
          `red (build)` with a surviving mutant. Group 1 ends ticked,
          group 2 unticked, and ralph exits non-zero.
        - A change with more groups than the cap: ralph stops at the cap
          with groups still unticked.
      owns: `templates/go/scripts/ralph.sh`, `test/ralph/**`
      discharges: INV-6 (Test, the ralph half), INV-7 (Test, composes INV-4
      and INV-6), INV-8 (Test)
      → `sh test/ralph/run-fixtures.sh`. First, remove the stop-on-failure
      branch and the cap, and confirm the cases fail, then restore. Report
      both exits.

- [ ] [P] **Rewrite `templates/go/.claude/skills/build/SKILL.md` around the
      `## N.` group unit.**
      - It reads `openspec/changes/<change>/tasks.md`.
      - `/build <change> --group <N>` runs exactly one unit:
        1. a fresh `task-executor` given only that group and the
           requirements it names;
        2. then a fresh `spec-reviewer`;
        3. then `tick.sh`.
      - Without `--group`, it loops over groups sequentially by default. It
        runs groups in parallel (at most 4) only when their touched-file
        sets do not overlap.
      - It never ticks by hand.
      owns: `templates/go/.claude/skills/build/SKILL.md`
      discharges: INV-3, INV-5 (Inspection)
      → Inspection: the unit hands over one group and never another
      group's tasks, and overlap forces sequential runs. Mechanical floor:
      `grep -q -- '--group' templates/go/.claude/skills/build/SKILL.md && grep -q 'tick.sh' templates/go/.claude/skills/build/SKILL.md && grep -q 'spec-reviewer' templates/go/.claude/skills/build/SKILL.md && ! grep -q 'docs/plans' templates/go/.claude/skills/build/SKILL.md`

- [ ] [P] **Rewrite `templates/go/.claude/agents/task-executor.md` to
      implement one group, stub-first.**
      1. Its input is one `## N.` group and the requirements that group
         names.
      2. It commits `red: <group>`, a compiling stub plus the failing test.
      3. It implements, then runs `make redgreen` against that commit.
      4. On `red (build)`, it runs `make mutate` scoped to the group's
         changed code.
      5. It hands its results to `/build` for review and `tick.sh`.
      It never edits `tasks.md` itself.
      owns: `templates/go/.claude/agents/task-executor.md`
      discharges: INV-3, INV-9 (Inspection)
      → Inspection: the stub-first commit is mandatory before
      implementation, and `red (assertion)` is reported only with that
      commit's SHA. Mechanical floor:
      `grep -q 'red: ' templates/go/.claude/agents/task-executor.md && grep -q 'make mutate' templates/go/.claude/agents/task-executor.md && ! grep -q 'docs/plans' templates/go/.claude/agents/task-executor.md`

- [ ] [P] **Add `templates/go/.claude/agents/spec-reviewer.md`, the
      read-only structured reviewer.**
      - The default `model:` is set from Wave 1's measurement.
      - Tools: read-only.
      - Its output is the verdict file `tick.sh` parses, byte for byte:
        - one coverage line per scenario the group names, naming a test or
          `none`;
        - a weakened/deleted-test field;
        - an out-of-scope-touch field.
      owns: `templates/go/.claude/agents/spec-reviewer.md`
      discharges: INV-10 (Inspection, the reviewer side; the Test is task
      2.3's)
      → Inspection: every field name `tick.sh` matches appears in the
      agent's output spec. Mechanical floor:
      `grep -q '^model:' templates/go/.claude/agents/spec-reviewer.md`, plus a
      grep for each verdict field name `tick.sh` uses

### Evidence

_(filled in by `/build` as each task lands)_

## Wave 4: docs and wiring

- [ ] [P] **Point `/harden` and `invariant-auditor` in `templates/go` at
      `openspec/` requirements and scenarios instead of `INV-n` lines.**
      owns: `templates/go/.claude/skills/harden/SKILL.md`,
      `templates/go/.claude/agents/invariant-auditor.md`
      discharges: none (a Consequence of the record)
      → Mechanical floor: `grep -q 'openspec/specs' templates/go/.claude/agents/invariant-auditor.md && ! grep -q 'INV-n' templates/go/.claude/agents/invariant-auditor.md`

- [ ] [P] **Rewrite `templates/go/CLAUDE.md`'s golden path to
      `propose → /build → archive`.**
      - Note that Node is in the dev shell, and that OpenSpec upgrades come
        only through `make rebase`.
      - Document `scripts/ralph.sh` and `scripts/tick.sh`.
      - Drop `/design` and `/plan`.
      - `AGENTS.md` is a symlink to this file, so do not touch it.
      owns: `templates/go/CLAUDE.md`
      discharges: none (a Consequence of the record)
      → Mechanical floor: `grep -q 'ralph.sh' templates/go/CLAUDE.md && ! grep -qE '^\| `/(design|plan) ' templates/go/CLAUDE.md`

- [ ] [P] **Update the root `flake.nix` `welcomeText` for the new golden
      path.**
      owns: `flake.nix`
      discharges: none (a Consequence of the record)
      → `nix flake show` parses it. Mechanical floor: `grep -q 'openspec' flake.nix`

- [ ] [P] **Wire the three new fixture suites into the root gate.**
      - The root `Makefile`'s `test` target runs `test/template-check/`,
        `test/tick/` and `test/ralph/`, each `|| fail=1`, never
        short-circuited.
      - `test/check/run-fixtures.sh`'s sandboxes stub the new suites too.
        Otherwise the copied Makefile cannot find them.
      - Add the new suite directories, plus `templates/go/scripts/tick.sh`,
        `ralph.sh` and `templates/go/Makefile`, to `.claude/settings.json`'s
        hook guard paths.
      - Update the root `CLAUDE.md` Commands and Hooks sections to match.
      owns: `Makefile`, `test/check/run-fixtures.sh`, `.claude/settings.json`,
      `CLAUDE.md`
      discharges: none. This keeps 0001's INV-5 (no short-circuit) intact
      as the gate grows.
      → `make check`

### Evidence

_(filled in by `/build` as each task lands)_

## Wave 5: close out

- [ ] **Run `/harden`.** `template-reviewer` signs off on the new golden
      path in `templates/go/CLAUDE.md` and on the `welcomeText`, as the
      record's Consequences require. `invariant-auditor` checks INV-1..10
      against the tree.
      owns: none
      discharges: none (a Demonstration of the Consequences sign-off)
      → Demonstration: both agents' reports, with any finding fixed or
      recorded here.

- [ ] **Amend root `docs/design/ARCHITECTURE.md`.**
      - Structure section: add the new `test/` suites.
      - Describe `templates/go`'s harness as OpenSpec plus our own executor.
      - Leave "`bootstrap.sh` and `rebase.sh` have no fixture suite" as
        known debt.
      owns: `docs/design/ARCHITECTURE.md`
      discharges: none (the record's Overview amendment)
      → `make arch`

- [ ] **Confirm 0005 is `accepted`, and run the full gate once.**
      owns: none
      discharges: none
      → `make check`

### Evidence

_(filled in by `/build` as each task lands)_

## Notes

- Every `Test` invariant has a fixture task:
  - INV-1 is 2.2.
  - INV-4, INV-6 and INV-10 are 2.3.
  - INV-6, INV-7 and INV-8 are 3.1.
  Each runs the by-hand revert-and-show-red proof, since there is no
  `make redgreen` at the root.
- Inspection invariants: INV-2 is 2.4, INV-3 is 3.2 and 3.3, INV-5 is 3.2,
  INV-9 is 3.3.
- Already-stamped projects (acme-tools, acme-whatsapp) are not migrated here.
  Neither is `.template.json`'s `rev: null`. Both are a separate record.
- The `bootstrap.sh`/`rebase.sh` fixture gap is unchanged by this plan.
