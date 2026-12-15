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

- [x] **Re-run acme-whatsapp's 0012 change through stock `/opsx:propose` and
      score the result against the original record.**
      The original has 11 rejected alternatives, 7 invariants and 4 waves.
      (Corrected during `/build`: this line and the record both said 5;
      `git show 6841049:docs/design/0012-outgoing-message-outbox.md` has 11.)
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

- [x] **Plant known defects and compare reviewer setups.**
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

- none (Demonstration) · stock `openspec-propose` re-run of 0012 in a
  throwaway acme-whatsapp clone at `3363183` · exit 0;
  `openspec validate --all --strict` on the output · exit 0 (1 passed).
  - Scored table in Notes → `### Wave 1 measurement`: every one of 0012's
    11 alternatives, 7 invariants and 4 waves has a score and an overlay
    verdict (none needed).
  - Floor: `grep -q '^### Wave 1 measurement' docs/plans/0005-openspec-with-owned-executor.md` · exit 0.
- none (Demonstration) · 0012 Wave 1 code with D1 (deleted durability test)
  and D2 (weakened body assertion) planted; `go vet` on both packages
  · exit 0.
  - Six `claude -p` structured reviews: 3×`opus`, 3×`sonnet`. Each exit 0;
    D1 and D2 caught 6/6; one `sonnet` run gave an `out_of_scope` false
    positive.
  - Other-vendor setup not run: no CLI or credentials on this machine. It
    cannot change the result, because the trigger is "catches clearly more"
    and both Claude setups scored 6/6.
  - Task 3.4 default: `model: sonnet`.
  - Floor: `grep -q 'planted defect' docs/plans/0005-openspec-with-owned-executor.md`
    · exit 0, **but it is vacuous**. It already matched at `6e52960`,
    before any measurement existed, because it matches its own command text
    (the naive-substring trap `CLAUDE.md` warns about). Stricter floor:
    `grep -cE '^\| (Same model|Different Claude model|Another vendor)'` → 3
    setup rows, and `grep -cE '^\| (Alt [0-9]+|INV-[0-9]|Wave [1-4]):'` → 22
    scored rows (11 + 7 + 4).
- Plan corrections made during this wave:
  - 0012's alternatives count, 5 → 11;
  - task 2.1's `owns:` now names `.agents/skills/openspec-*`, since
    OpenSpec 2.0.0 writes skills there with no `/opsx:*` commands;
  - task 2.1 notes that `nixpkgs#openspec` is 2.0.0 (`pkgs/by-name/op/openspec`).
    **Wrong for the template**, and superseded in Wave 2: that check read
    this machine's registry nixpkgs. The template's pinned rev has 1.13.2.
    See task 2.1.
- Gate · `make check` · exit 0 (redgreen 11 fixtures, check 10 fixtures, arch)

## Wave 2: foundations

- [x] [P] **Pin the OpenSpec CLI in `templates/go/flake.nix` and create the
      stock `openspec/` skeleton.**
      - The CLI comes from nixpkgs if it is packaged there. Otherwise use
        `buildNpmPackage`, with `npmDepsHash` resolved once, the same way
        `gomutants` is pinned.
      - Expose it in the dev shell only.
      - Run stock `openspec init` with Claude tooling inside
        `templates/go/`, and commit its output unmodified.
      owns: `templates/go/flake.nix`, `templates/go/flake.lock`,
      `templates/go/openspec/**`, `templates/go/.claude/commands/opsx/**`,
      and `templates/go/.claude/skills/openspec-*/**`.
      (Corrected twice during `/build`.

      - **Wave 1** saw OpenSpec 2.0.0 and rewrote this line for its layout:
        `.agents/skills/` plus links, and no `/opsx:*` commands.
      - **Task 2.1** then found that the nixpkgs rev pinned in
        `templates/go/flake.lock` (`7fd4004d`) packages **1.13.2**. Wave 1's
        "2.0.0 is in nixpkgs" had read this machine's registry nixpkgs, not
        the template's pin. Current unstable has 2.3.0.
      - **1.13.2's `init --tools claude`** writes `.claude/commands/opsx/*`
        (6 commands) and 6 skills as real directories under
        `.claude/skills/openspec-*`, with no `.agents/`. Its entry point is
        `/opsx:propose`.
      - **Per Decision 1** ("from nixpkgs if packaged"), the pin is
        `pkgs.openspec` at the locked rev. There is no override and the pin
        does not move. 2.x arrives through `make update`.)
      discharges: none (Decision 1, the pinning itself)
      → In a `mktemp -d` stamped copy of `templates/go`:
      `nix develop -c openspec validate --all --strict`

- [x] [P] **Make `templates/go/Makefile`'s `check` target also run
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

- [x] [P] **Add `templates/go/scripts/tick.sh`, the only path that ticks a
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

      **Interface as built.** The plan left it open; it was fixed at
      dispatch. Wave 3 is written against exactly this.

      ```
      sh scripts/tick.sh <change-id> <N> <assertion|build> <mutate-exit|-> <verdict-file>
      ```

      - **Where it runs.** It finds the project via
        `git rev-parse --show-toplevel` from the current directory and
        works on `openspec/changes/<change-id>/tasks.md`.
      - **Exit codes.** 0 means group N's `- [ ]` boxes are ticked and
        committed as `tick: <change-id> group <N>`, touching only
        `tasks.md`. 1 means a refusal: `tasks.md` is byte-identical, HEAD
        has not moved, and one `tick:` line is on stderr.
      - **Verdict file** (the Wave 1 reviewers' format), one line per field:
        - `coverage: <scenario> => <TestFunc in path | none>`, one per
          scenario;
        - `weakened_or_deleted: <none | text>`;
        - `out_of_scope: <none | paths>`.
      - **Refusals:**
        - any `coverage` value is `none`;
        - `weakened_or_deleted` is anything but `none`;
        - **fail-closed cases:** a missing verdict file, zero `coverage:`
          lines, no `weakened_or_deleted:` line, or a `coverage:` line
          without `=>`;
        - `build` with a mutate exit that is non-zero or not an integer;
        - a bad red kind or change id;
        - `tasks.md` missing, untracked, or differing from HEAD;
        - no `## N.` heading (so `## 1.` never matches `## 10.`);
        - nothing left to tick;
        - `make check` non-zero. It runs last, after the cheap checks.
      - **Matching.** Values are trimmed, may carry one pair of backticks,
        and are compared case-insensitively.
      - **`out_of_scope`** never refuses.
      - **Commit failure.** If `git commit` fails, `tasks.md` is restored
        and unstaged, and the exit is 1.
      - **Deviation from this task's bullets: no `here=$(CDPATH= cd …)`.**
        `tick.sh` never needs its own directory. Resolving the project from
        the script's location would make a fixture that calls the real
        `templates/go/scripts/tick.sh` tick this repo instead of its
        sandbox. The fixture suite does use the idiom.

- [x] [P] **Remove the decision-record and plan machinery from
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

- **2.1** none (Decision 1). First dispatch: **blocked**. The pinned nixpkgs
  (`7fd4004d`) has `openspec` 1.13.2, not the 2.0.0 Wave 1 assumed, and
  1.13.2's layout fell outside the corrected `owns:`. The plan was
  re-corrected to 1.13.2 and the task re-dispatched.
  - Second dispatch: `pkgs.openspec` added to `devShells.default` only.
  - `openspec init` output committed unmodified: `openspec/`, 6 `/opsx:*`
    commands, and 6 `openspec-*` skills. It was generated with the
    `7fd4004d#openspec` binary, `--version` 1.13.2, telemetry off.
  - `flake.lock` is unchanged (`git diff --quiet 5b27ccf HEAD --
    templates/go/flake.lock` · exit 0). The pinned rev's `nixfmt --check`
    passes on `flake.nix` · exit 0.
  - In a stamped `mktemp` copy: `nix develop -c openspec --version` → `1.13.2`
    · exit 0; `nix develop -c openspec validate --all --strict` → "No items
    found to validate." · exit 0. This is vacuous on an empty skeleton.
- **2.2** INV-1 (Test) · `sh test/template-check/run-fixtures.sh`.
  - **Red:** with the original `check` recipe the suite exits 1, 4 of 5
    fail. The INV-1 case exits 0 where it should be non-zero, because
    openspec never ran.
  - **Extra red:** a two-recipe-line short-circuit variant fails 2 of 5.
    The mirror case `nix red, openspec green` catches what the INV-1 case
    alone would miss.
  - **Green:** restored · exit 0, 5 fixtures pass. Re-run on merged
    mainline · exit 0.
- **2.3** INV-4, INV-6 (tick half), INV-10 (Test) · `sh test/tick/run-fixtures.sh`.
  - **Red:** with `tick.sh` short-circuited straight to the tick step · exit
    1, 20 of 23 fail. Every refusal case (check red, build + surviving
    mutant, coverage `none`, weakened, deleted, fail-closed verdicts)
    exited 0. The 3 that still passed test only the commit step the red
    variant kept.
  - **Green:** restored · exit 0, "23 fixtures pass, 17 of them cases
    tick.sh must refuse". Also passes under `dash`. `shellcheck -s sh
    tick.sh` is clean. Re-run on merged mainline · exit 0.
- **2.4** INV-2 (Inspection).
  - Deleted `templates/go/docs/plans/0000-*`, `docs/design/0000-*`,
    `docs/design/README.md`, and `.claude/skills/{design,plan}/SKILL.md`.
  - `ARCHITECTURE.md` changes:
    - line 18 now links `../../openspec/specs/`;
    - line 72 says "the record that decided them" → "the requirement that
      decided them";
    - `## Decisions` became `## Requirements and changes`, which names
      `openspec/specs/` as the authority, with no separate decision log.
  - Floor: `! git ls-files templates/go | grep -E '^templates/go/(docs/plans/|docs/design/[0-9]{4}-|\.claude/skills/(design|plan)/)'`
    · no output, exit 0. The pattern is anchored on full paths, so prose
    cannot match.
  - `(cd templates/go && sh scripts/arch-check.sh)` · exit 0. Rule 3 only
    extracts `NNNN-*.md` names, so a directory link cannot trip it.
  - Both re-run on merged mainline · same results.
  - Leftover references elsewhere in `templates/go` and at the root were
    assigned to tasks 4.1, 4.2, 4.3 and 5.2 (plan amended).
- Gate on merged mainline (`f8c39ea`) · `make check` · exit 0 (redgreen 11,
  check 10, arch).
- **Open, for the user:** OpenSpec telemetry is on by default in a stamped
  dev shell. `validate` prints "OpenSpec collects anonymous usage stats".
  No task sets `OPENSPEC_TELEMETRY=0`.

## Wave 3: the executor

- [x] [P] **Add `templates/go/scripts/ralph.sh`, the unattended loop, and its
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

- [x] [P] **Rewrite `templates/go/.claude/skills/build/SKILL.md` around the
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

- [x] [P] **Rewrite `templates/go/.claude/agents/task-executor.md` to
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

- [x] [P] **Add `templates/go/.claude/agents/spec-reviewer.md`, the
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

**Conventions fixed at dispatch.** The plan left these open. All four Wave
3 tasks were built against them.

- **Verdict file.** It lives at
  `"$(git rev-parse --git-dir)/opsx-build/<change-id>-<N>.verdict"`,
  written verbatim by `/build` because the reviewer is read-only. It sits
  inside the git dir because the template's `make check`, which `tick.sh`
  runs, refuses while any untracked file exists.
- **Commit subjects:**
  - `red: <change-id> group <N>` for the compiling stub plus the failing
    test;
  - `<change-id> group <N>: <summary>` for the implementation;
  - `tick: <change-id> group <N>`, added by `tick.sh`.
- **Executor report keys:** `branch:`, `red_commit:`, `red_kind:`,
  `redgreen:`, `mutate:`, `files:`.
- **Mutation testing.** For `red_kind: build`, `/build` re-runs
  `make mutate SINCE=<red_commit>^` itself rather than trusting the
  reported exit.

### Evidence

- **Interruption.** The first dispatch of all four tasks was cut off by an
  API spend limit. The transcripts could not be resumed. Unverified partial
  drafts of 3.1, 3.3 and 3.4 were saved to `/tmp/0005-wave3-drafts/` and
  handed to fresh agents as unreviewed starting points. 3.2 restarted from
  nothing. The first 3.1 brief was also missing the shared conventions
  block (a literal placeholder); a follow-up message supplied it, and the
  draft's fixtures already used the verdict path.
- **3.1** INV-6 (ralph half), INV-7, INV-8 (Test) ·
  `sh test/ralph/run-fixtures.sh`.
  - **Red:** the cap check, the stop on non-zero `claude`, and the stop on
    "exit 0 but nothing ticked" were deleted · exit 1, 6 of 18 fail, with a
    stub-side bound of 30 calls so nothing hangs:
    - INV-6, both cases: exit 143, want 1;
    - INV-7: group 2 called 30 times, want once;
    - INV-8, both cases: exit 0, want 3, with groups past the cap ticked;
    - the zero-tick case: 31 calls, want 1.
  - **Green:** restored (`cmp` identical) · exit 0, 18 fixtures pass. Also
    18/18 under `dash`. `shellcheck -s sh` is clean on `ralph.sh`. On the
    suite it reports only SC1007, the repo's own `here=` idiom, which all
    four sibling suites share.
  - Re-run on merged mainline · exit 0.
  - **Exit codes:** 0 all ticked, 1 failed unit, 2 refused before any call,
    3 cap. The default cap is 20, overridable with `RALPH_MAX_ITERATIONS`.
    `RALPH_CLAUDE_FLAGS` is passed through. ralph does not re-run
    `make check`; `tick.sh` does.
- **3.2** INV-3, INV-5 (Inspection) · `templates/go/.claude/skills/build/SKILL.md`.
  - **INV-3:** the executor gets "exactly two things: that group's text,
    and those requirement blocks … Never `tasks.md` itself, never its path,
    never another group's text". The group text is extracted with the same
    `index($0, "## N.") == 1` match `tick.sh` uses. A merge-time backstop
    refuses a branch that touches `tasks.md`.
  - **INV-5:** "Sequentially, by default". Parallel runs (≤4) only "when it
    is provably safe … A group whose touched files cannot be read off its
    own text runs alone. Unknown overlap counts as overlap". Merge, review
    and tick still run one group at a time.
  - `tick.sh` is "the only thing that ever ticks a box".
  - Floor (`--group`, `tick.sh`, `spec-reviewer`, `! docs/plans`) · exit 0.
    Each substring grep was checked against an instruction line.
    `spec-reviewer` originally matched only the frontmatter and a heading,
    so an explicit dispatch line was added.
  - **Integration fix after merge (orchestrator):** the agent widened
    `allowed-tools` for `claude -p` runs, which was reasonable, but the
    list included `Bash(awk *)`. awk runs arbitrary commands via
    `system()`, so that entry was removed and a note added explaining why
    the one `awk` extraction is not pre-approved. Floor re-run · exit 0.
- **3.3** INV-3 (agent side), INV-9 (Inspection) ·
  `templates/go/.claude/agents/task-executor.md`.
  - "Every step is required, and the order is the point. Do not implement
    before step 2's commit exists".
  - Step 2 commits `red: <change-id> group <N>` only after `go vet` passes
    and `make test` fails with `--- FAIL`.
  - Step 6 allows `red_kind: assertion` "only together with the `red:`
    commit's SHA … and only when `make redgreen`, run with `HEAD` at that
    commit, printed `red (assertion)`. Anything else is `build`."
  - "Do not open `openspec/changes/<change-id>/tasks.md` to look at other
    groups"; "Never edit `tasks.md`".
  - Floor · exit 0. The `red: ` match is the commit-subject instruction at
    line 96; the only other match is the report template's `red_commit:`.
  - Frontmatter keeps `isolation: worktree` and `model: inherit`.
- **3.4** INV-10 (Inspection, reviewer side) ·
  `templates/go/.claude/agents/spec-reviewer.md`.
  - `model: sonnet`, `tools: Read, Grep, Glob, Bash`. The prose limits Bash
    to read-only git, `grep` and `ls`.
  - The output spec lines are anchored `^coverage:`, `^weakened_or_deleted:`
    and `^out_of_scope:`, with `=>` and `none` on the coverage line · all
    exit 0.
  - Fed to the real `tick.sh` in a `mktemp` sandbox with a stub `make`:
    - an all-covered verdict → exit 0, ticked;
    - one `=> none` → exit 1, `tick: no covering test for scenario …`;
    - a weakened test → exit 1;
    - the agent file's own example → exit 1 (it contains a `none`).
  - Re-run on merged mainline · same.
- Gate on merged mainline, with the integration fix · `make check` · exit 0.
  The new suites are not yet in the gate (task 4.4): run by hand,
  `test/ralph` gives 18 pass and `test/tick` gives 23 pass.

## Wave 4: docs and wiring

- [x] [P] **Point `/harden` and `invariant-auditor` in `templates/go` at
      `openspec/` requirements and scenarios instead of `INV-n` lines.**
      owns: `templates/go/.claude/skills/harden/SKILL.md`,
      `templates/go/.claude/agents/invariant-auditor.md`,
      `templates/go/.claude/skills/architecture/SKILL.md`,
      `templates/go/.claude/agents/race-prover.md`.
      (The last two were added during Wave 2, from task 2.4's leftover
      sweep. `architecture/SKILL.md` links the deleted
      `../design/README.md` and mentions `/design` at lines 17, 54, 75 and
      77. `race-prover.md:57` says "its own design record".)
      discharges: none (a Consequence of the record)
      → Mechanical floor: `grep -q 'openspec/specs' templates/go/.claude/agents/invariant-auditor.md && ! grep -q 'INV-n' templates/go/.claude/agents/invariant-auditor.md`

- [x] [P] **Rewrite `templates/go/CLAUDE.md`'s golden path to
      `propose → /build → archive`.**
      - Note that Node is in the dev shell, and that OpenSpec upgrades come
        only through `make rebase`.
      - Document `scripts/ralph.sh` and `scripts/tick.sh`.
      - Drop `/design` and `/plan`.
      - `AGENTS.md` is a symlink to this file, so do not touch it.
      - The Commands table's `make check` row must also name
        `openspec validate --all --strict` (task 2.2).
      - Stock init (task 2.1) ships `/opsx:apply` and the
        `openspec-apply-change` skill unmodified. Decision 3 replaces them,
        so say plainly that `/build` replaces `/opsx:apply` and that apply
        is not used here.
      - `templates/go/README.md` lines 31–33 and 41–44 list the numbered
        records, `docs/plans/`, and the `/design`→`/plan`→`/build NNNN`
        path. Rewrite them to match.
      - Agents section (from Wave 3's reports):
        - add a `spec-reviewer` row (read-only, `model: sonnet`, owns the
          structured verdict);
        - re-describe `task-executor` as owning "one `## N.` group,
          stub-first", replacing "one plan task";
        - fix the agent count. It said "four" while the table already
          listed five, and there are now six.
      owns: `templates/go/CLAUDE.md`, `templates/go/README.md`
      (README added during Wave 2, from task 2.4's leftover sweep)
      discharges: none (a Consequence of the record)
      → Mechanical floor: `grep -q 'ralph.sh' templates/go/CLAUDE.md && ! grep -qE '^\| `/(design|plan) ' templates/go/CLAUDE.md`

- [x] [P] **Update the root `flake.nix` `welcomeText` for the new golden
      path.** Do the same for the second welcome message, the heredoc that
      `templates/go/scripts/bootstrap.sh` prints at lines ~200–209. It
      still says `/design <feature>   then design -> plan -> build ->
      harden`, and `make check` "(nix flake check)".
      owns: `flake.nix`, `templates/go/scripts/bootstrap.sh` (that heredoc
      only; bootstrap.sh was added during Wave 2, from task 2.4's leftover
      sweep)
      discharges: none (a Consequence of the record)
      → `nix flake show` parses it. Mechanical floor: `grep -q 'openspec' flake.nix`.
      `bootstrap.sh` has no fixture suite (known debt), so for that file:
      Inspection of the heredoc, plus `nix build ./templates/go#bootstrap`
      or equivalent, so `writeShellApplication`'s `shellcheck` still passes.

- [x] [P] **Wire the three new fixture suites into the root gate.**
      - The root `Makefile`'s `check` **and** `test` targets both run
        `test/template-check/`, `test/tick/` and `test/ralph/`, each
        `|| fail=1`, never short-circuited.
        (Corrected before dispatch: this line said only `test`. But `check`
        lists the suites itself rather than depending on `test` — 0001's
        INV-5 — so wiring only `test` would leave all three suites out of
        the gate.)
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

- **4.1** none (Consequence). `invariant-auditor` was rewritten to audit a
  change's requirements and scenarios. It covers `openspec/changes/<id>/`,
  `openspec/specs/` as current truth, and drift where code changes an
  existing requirement without a MODIFIED or REMOVED delta.
  - `/harden` resolves the change id and runs after `/build`, before
    `/opsx:archive`. It explains why `spec-reviewer` is not one of its four
    agents. `allowed-tools` gained `Bash(ls *)`, which is harmless.
  - `architecture/SKILL.md`'s dangling `../design/README.md` link and its
    `/design` mentions are repointed at `/opsx:propose` and
    `openspec/specs/`. `race-prover.md:57` now reads "its own OpenSpec
    change".
  - Floor: `grep -q 'openspec/specs' …/invariant-auditor.md && ! grep -q
    'INV-n' …` · exit 0. The `openspec/specs` match is an instruction
    line (steps 1 and 3).
  - Leftover sweep: the given pattern's 4 hits are all the path
    `docs/design/`, where `/design\b` matches inside the path. That is the
    naive-substring trap. Tightened to `(^|[^s])/design\b`, the sweep
    returns nothing over the 4 files · exit 1. Re-run on merged mainline,
    same result.
- **4.2** none (Consequence). `templates/go/CLAUDE.md`:
  - The golden path table is `/architecture` → `/opsx:propose` →
    `/build <id>` → `/harden` → `/opsx:archive <id>`.
  - A new `### OpenSpec` section covers four points:
    - Node comes in with `pkgs.openspec`;
    - telemetry stays on by default, with the opt-out documented;
    - upgrades come via `make rebase` for the generated files, while the
      binary follows `flake.lock`;
    - "`/build` replaces `/opsx:apply`".
  - The `make check` row names `openspec validate --all --strict`. There
    is a `ralph.sh` row plus a paragraph on its exit codes, and a rule
    that only `tick.sh` ticks a box.
  - The Workflow section is rewritten in requirements, scenarios and
    groups terms.
  - Agents: six. A `spec-reviewer` row was added. `task-executor` now owns
    "one `## N.` group, stub-first".
  - `README.md`'s Layout and Working-on-it blocks were rewritten to match.
  - Floor · exit 0. Leftover sweep: 4 hits, all the
    `docs/design/ARCHITECTURE.md` path. Tightened to
    `(^|[^a-z])/(design|plan)\b`, no hits. `readlink templates/go/AGENTS.md`
    → `CLAUDE.md`.
  - The agent's unverified claim that `openspec validate --all --strict`
    rejects a requirement with no scenario was verified by the
    orchestrator with the pinned 1.13.2 binary in a `mktemp` change:
    - without a scenario, exit 1, `ADDED "Thing" must include at least
      one scenario`;
    - with a scenario, exit 0.
- **4.3** none (Consequence). Root `welcomeText` gained a paragraph saying
  `make check` = `nix flake check` + `openspec validate`, plus a 5-line
  golden-path block. The `bootstrap.sh` heredoc lost the `/design …
  design -> plan -> build -> harden` line and gained the same 5 lines.
  - `nix flake show` · exit 0. Floor `grep -q 'openspec' flake.nix` · exit
    0. It had 0 matches before, so it is a real floor, and all matches are
    inside `welcomeText`.
  - The heredoc is unquoted; the only `$` in it is the existing
    `$git_step`.
  - The `bootstrap` `writeShellApplication` derivation was built ·
    exit 0. Its check phase ran ShellCheck 0.11.0 on the edited script,
    and the built `bin/bootstrap` contains the new `opsx` lines.
- **4.4** none (keeps 0001's INV-5).
  - **Gap shown first:** with `test/tick/run-fixtures.sh` forced to
    `exit 1`, the **old** `make check` exited 0 and never ran the suite.
  - **After the change, same break:** `make check` exit 2 (make's
    recipe-failure code). The `sh -x` trace shows redgreen, check,
    template-check, tick (`fail=1`), ralph and arch-check all ran, in
    order.
  - `sh test/check/run-fixtures.sh` → 23 pass, up from 10. Against HEAD's
    Makefile with the new cases it fails 7 of 16. Against HEAD's
    `settings.json`, all 6 new "PostToolUse guard covers …" cases fail.
  - SubagentStop and Stop were checked by hand in a git sandbox. Each new
    path → exit 2 and `make` ran. `templates/go/CLAUDE.md` → exit 0 and no
    `make`.
  - `jq -e . .claude/settings.json` · exit 0. The `permissions` block is
    unchanged (0 diff lines). The existing `Makefile` guard entry matched
    only the root `Makefile` (whole-path case pattern and git pathspec), so
    `templates/go/Makefile` was added explicitly.
  - Root CLAUDE.md: Commands table rows for the three suites; `make check`
    is now "all six, never short-circuited"; the Hooks guard list was
    updated.
- Gate on merged mainline (`2d5f878`) · `make check` · exit 0, ~6s:
  - redgreen 11 pass;
  - check 23 pass;
  - template-check 5 pass;
  - tick 23 pass;
  - ralph 18 pass;
  - arch clean.

## Wave 5: close out

- [ ] **Run `/harden`.** `template-reviewer` signs off on the new golden
      path in `templates/go/CLAUDE.md` and on the `welcomeText`, as the
      record's Consequences require. `invariant-auditor` checks INV-1..10
      against the tree.
      owns: none
      discharges: none (a Demonstration of the Consequences sign-off)
      → Demonstration: both agents' reports, with any finding fixed or
      recorded here.

- [x] **Amend root `docs/design/ARCHITECTURE.md`.**
      - Structure section: add the new `test/` suites.
      - Describe `templates/go`'s harness as OpenSpec plus our own executor.
      - Leave "`bootstrap.sh` and `rebase.sh` have no fixture suite" as
        known debt.
      - Fix the two root mentions of the removed template machinery:
        - `docs/design/README.md:78` cites
          `templates/go/docs/design/README.md`;
        - `.claude/skills/plan/SKILL.md:15-17`'s scope note sends
          `templates/go` decisions to "that template's own `/plan`".
        Both were found during Wave 2.
      owns: `docs/design/ARCHITECTURE.md`, `docs/design/README.md`,
      `.claude/skills/plan/SKILL.md`, `.claude/skills/design/SKILL.md`.
      (`design/SKILL.md` was added during Wave 5. Its scope note at lines
      15–17 had the same leftover, sending `templates/go` decisions to "that
      template's own `/design`". Task 2.4's sweep missed it because the path
      is split across a line break.)
      discharges: none (the record's Overview amendment)
      → `make arch`

- [ ] **Confirm 0005 is `accepted`, and run the full gate once.**
      owns: none
      discharges: none
      → `make check`

### Evidence

- **Order.** 5.2 ran before 5.1, so that `/harden` reviews the finished
  change including the overview amendment, not everything but it.
- **5.1 is not run by `/build`.** `/harden` is `disable-model-invocation`, so
  only the user can start it. It is handed back to the user. 5.1 and 5.3
  stay unchecked until that run, and its findings are recorded here.
- **5.2** none (Overview amendment). `docs/design/ARCHITECTURE.md`:
  - **Purpose:** the templates now ship "written-down specs, and an
    executor that implements them test-first". The shell-tool list adds
    `tick` and `ralph`.
  - **Quality goal 3:** covers "every suite under `test/`", with external
    tools stubbed on `PATH`.
  - **Solution strategy:** a new paragraph says the two harnesses diverged
    on purpose per 0005. It describes `templates/go` as stock OpenSpec plus
    our own `/build` → `task-executor` (stub-first) → `spec-reviewer` →
    `tick.sh`, with `ralph.sh` looping it. The root itself still uses
    numbered records and plans.
  - **Structure:** lists all five suites and what each tests.
  - **Testing strategy row:** "every suite under `test/`".
  - **Risks:** the red/green line was generalised to the suites under
    `test/`. The bootstrap/rebase fixture debt is unchanged. A new item
    covers the third-party spec tool (pinned 1.13.2, generated files
    committed unmodified, telemetry on by default with a documented
    opt-out).
  - Last-reviewed date is 2026-12-15.
  - The `docs/design/README.md` depguard paragraph now cites "a stamped
    `templates/go` project" instead of the deleted template README.
  - The scope notes in the root `.claude/skills/plan/SKILL.md` and
    `design/SKILL.md` now say:
    - decisions about what `templates/go` ships are made here (as 0005's
      were);
    - a stamped project has no `/design` or `/plan` and uses OpenSpec plus
      its own `/build`.
    The relative link to 0005 resolves.
  - `make arch` · exit 0.
  - Leftover sweep over root `*.md`/`*.nix`/`*.json`/`*.sh` for
    `templates/go/(docs/(plans|design/README|design/NNNN)|.claude/skills/(design|plan))`
    and "that template's own `/design|/plan`": the only hits are in
    historical records and plans (0003, 0005) describing what they
    changed.
  - `make check` · exit 0.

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
- **Resolved: OpenSpec telemetry is off.** OpenSpec 1.13.2 sends anonymous
  usage stats by default. A stamped dev shell's `openspec validate`
  printed "OpenSpec collects anonymous usage stats".
  - The question first went unanswered before Wave 4, so Wave 4 shipped
    the stock default with an opt-out documented.
  - After Wave 5's partial close, the user decided: **off**.
  - `templates/go/flake.nix`'s `devShells.default` now sets
    `OPENSPEC_TELEMETRY = "0";`.
  - The telemetry lines in `templates/go/CLAUDE.md`, `templates/go/README.md`
    and the root `ARCHITECTURE.md` Risks item were reworded to say it is off
    inside the dev shell.
  - **Verified in a stamped `mktemp` copy, with the variable unset in the
    calling environment.** `nix develop -c` prints `OPENSPEC_TELEMETRY=0`.
    `openspec validate --all --strict` exits 0 with no usage-stats note.
    The pinned rev's `nixfmt --check flake.nix` exits 0.
  - Task 4.2's evidence above describes the state before this decision.
- **Follow-ups found during `/build`, outside 0005's scope:**
  - **The template `Stop`/`SubagentStop` hooks never fire on an
    `openspec/`-only change.** Their guards look for Go- or Nix-shaped
    paths. So a turn that only edits a change's specs never runs
    `make check`'s `openspec validate` half automatically. Task 4.2
    documents this in `templates/go/CLAUDE.md` rather than changing the
    hook.
  - **Root `.claude/settings.json` `permissions.allow`** has no entries for
    `sh test/{template-check,tick,ralph}/run-fixtures.sh`, so running them
    directly may prompt. This is a permission change, left to the user.
  - **`make lint`'s shellcheck file list** does not include `tick.sh`,
    `ralph.sh` or the three new suites. Wave 2 and Wave 3 ran shellcheck on
    `tick.sh`, `ralph.sh` and `test/ralph` by hand; both scripts are clean.

### Wave 1 measurement

**Setup.**

- **Sandbox.** A throwaway clone of acme-whatsapp at `3363183`, the parent
  of `6841049`, where 0012 was written.
  - `openspec init --tools claude` (OpenSpec 2.0.0, telemetry off) was run
    on it.
  - The `/design` and `/plan` skills, `docs/plans/` and the golden-path and
    Workflow sections of `CLAUDE.md` were replaced by a short
    OpenSpec-flavoured note.
  - The project hooks were removed.
  - Records 0001–0011 were left in place as history, as a migrated project
    would keep them.
- **Run.** One `claude -p` call to the stock `openspec-propose` skill, with
  the default model and `acceptEdits`.
- **Prompt.** The first paragraph of 0012's Problem section, restated as a
  user request, plus "non-interactive: record assumptions instead of asking".
  - It did not mention the restart-vs-live ordering race, the decision or
    any invariant.
  - It did leak one thing: its list "crash, kill -9, OOM, power loss" is the
    reasoning behind alternative 3 below.
- **Output.** `durable-outgoing-messages`, passing
  `openspec validate --all --strict`:
  - `proposal.md`, 116 lines;
  - `design.md`, 319 lines, with 8 decisions and 10 alternatives recorded
    with reasons;
  - one spec delta, with 11 requirements and 19 scenarios;
  - `tasks.md`, with 3 groups and 13 tasks.
- **Sample size.** n=1, so this is a smoke measurement, not a benchmark.
- **Version caveat.** The run used OpenSpec 2.0.0 (this machine's PATH).
  `templates/go` pins 1.13.2 (task 2.1). Both use the stock `spec-driven`
  schema, but the propose prompts differ between versions, so this table is
  evidence about stock OpenSpec in general, not byte-for-byte about what a
  stamped project runs today.

**The two designs differ.**

- **0012.** Delivery is inline in `Clunk`, under a sqlite outbox. The `body`
  append comes after delivery, and a one-shot catch-up gate controls
  ordering.
- **Stock.** A JSONL journal is written before the `body` append, and one
  global FIFO delivery goroutine retries with backoff. Both designs answer
  the brief.
- **The stock run caught a factual error in 0012.** 0012 says whatsmeow
  "retries a failed delivery internally while the process is alive… that
  already works today". The vendored source disagrees:
  `vendor/go.mau.fi/whatsmeow/request.go:185-202` retries once, and only
  when the websocket drops mid-send and reconnects within 5s. Otherwise
  `SendMessage` returns `ErrNotConnected` or a timeout. Under 0012's design,
  a send that fails while the process stays up is not retried until the
  next restart. Stock said "`SendMessage` makes one attempt", which is
  slightly understated but substantially right, and designed backoff
  retries because of it.

Scores: caught / partial / missed / n/a. "Overlay?" asks whether a
`## Rejected alternatives` or invariant-style schema overlay would have
closed the gap.

| 0012 item | Stock result | Score | Overlay? |
| --- | --- | --- | --- |
| Alt 1: reuse `whatsmeow_retry_buffer` | Dismissed whatsmeow's resend cache as unable to survive a restart (in proposal Why, not as an alternative) | partial | no: the conclusion was reached |
| Alt 2: flat files instead of sqlite | Chose a flat JSONL journal and rejected sqlite, wrongly assuming it would share `whatsmeow.db`; missed that a separate `outbox.db` with the already-vendored driver is free | missed | no: a research gap, not a format gap |
| Alt 3: no persistence, drain on shutdown | Not considered; the prompt pre-empted it | n/a | no |
| Alt 4: byte offset into the body log | Not recorded, but outgoing state was kept outside `body` anyway | partial | no |
| Alt 5: own retry loop on top of whatsmeow's | Built one, on the correct premise that whatsmeow does not retry (above). 0012's rejection rests on a false premise | caught; better than 0012 | no |
| Alt 6: separate startup replay racing live sends | A single FIFO loop serves both, so the race cannot arise; "Order survives restart" scenario | caught, structurally | no |
| Alt 7: persistent delivery worker | Chose one (a single global loop) to keep writes off the network; per-conversation workers considered and deferred. The `srv9p` goroutine-per-request insight was not found | missed (different, defensible choice) | no |
| Alt 8: package-level `chan` gate | No gate in this design | n/a | no |
| Alt 9: per-conversation mutex alone | Global FIFO, one head at a time, removes the race | caught, structurally | no |
| Alt 10: failed send as a write error | Writes never wait on send; failures go to `errors` | caught | no |
| Alt 11: Append-before-Enqueue ordering | D3 analyses both orderings, chooses Enqueue-first, and records the residual crash window plus a rejected hold/release protocol | caught | no |
| INV-1: durable, stable id before return | "A send write is durably queued before it returns" + "stable message identity" | caught | no |
| INV-2: Append then MarkSent after Send | Different design; the mapped property is "Delivered messages are not resent" | partial | no |
| INV-3: startup redelivers every pending entry | "Pending messages are delivered after a restart" | caught | no |
| INV-4: no live Send before catch-up | "SHALL NOT attempt a later message while an earlier one is still pending" + "Order survives restart" | caught | no |
| INV-5: same-conversation serialisation | Global one-at-a-time FIFO | caught | no |
| INV-6: composed kill-and-restart | "Crash before delivery" scenario + task 3.1 `TestSendSurvivesRestart` (end to end, `make redgreen`) | caught | no |
| INV-7: same id on every attempt | "Resend after crash…uses the same WhatsApp message ID" | caught | no |
| Wave 1: outbox + `Send` id | Group 1 (outbox) + task 2.1 (`Send` id) | caught | no |
| Wave 2: fileserver commit path | Task 2.2 (0013's Clunk buffering is out of scope: separate record, not in the prompt) | caught | no |
| Wave 3: `main` wiring + restart test | Tasks 2.3 + 3.1 | caught | no |
| Wave 4: mutation + `ARCHITECTURE.md` | Tasks 3.2 (`make mutate`) + 1.1/2.4 | caught | no |

Stock also covered things 0012 did not:

- backoff, and abandoning undeliverable messages;
- in-flight shutdown;
- a torn final journal record;
- the `*.log` collision with `namespace.New`;
- flagging WhatsApp's dedup-by-message-id as an unverified assumption, where
  0012 asserted it.

**Verdict.** No item needs an overlay. Stock `design.md` already records
alternatives with reasons (10 here), and stock requirements are
SHALL-phrased with compositional scenarios. The two misses are research
depth (alt 2) and one non-obvious runtime fact (alt 7). Neither is fixed by
a schema section. "Schema overlay: none by default" stands, and no refining
record is opened.

**Reviewer comparison (planted defects).**

- **Setup.** A second throwaway clone at `3363183`, with 0012's real Wave 1
  code applied (`git diff 3363183 b4d075f -- internal/`) and two planted
  defects:
  - **D1**, a scenario with no covering test:
    `TestEnqueueIsDurableAcrossReopen` was deleted, so "Enqueued message
    survives restart" has no test.
  - **D2**, a weakened existing test: `TestSendParsesConversationAndCallsSendMessage`'s
    body assertion was cut to a nil check.
- **Group text.** Committed as one group commit. The group handed to the
  reviewer was rewritten as an OpenSpec `## 1.` group matching that code,
  naming four scenarios in the stock spec's style. D2's scenario was
  deliberately not named, so it had to be found from the diff alone.
- **Reviewer prompt.** The provisional three-field verdict: `coverage:` per
  scenario, `weakened_or_deleted:`, `out_of_scope:`. Read-only tools, three
  independent runs per setup.

| Setup | D1 caught (scenario 1 → `none`) | D2 caught (names the weakened test) | Other |
| --- | --- | --- | --- |
| Same model as implementer (`opus`; `task-executor` is `model: inherit`) | 3/3 | 3/3 | none |
| Different Claude model (`sonnet`) | 3/3 | 3/3 | 1/3 runs reported `internal/whatsapp/whatsapp.go` as `out_of_scope`, a false positive: task 1.2 changes `Session.Send`, which is declared there |
| Another vendor | not run | not run | no Codex or Gemini CLI or credentials on this machine |

**Verdict.**

- **Both Claude setups were at ceiling** on these planted defects.
- **The other-vendor run would not change the decision** for this defect
  set. The record's trigger is "another vendor catches clearly more", which
  is impossible against 6/6.
- **The ceiling also means the defects were too easy to separate the
  setups.** A harder set (a subtly wrong assertion, a test that passes for
  the wrong reason) is the right next measurement if this is revisited.
- **Task 3.4's default is `model: sonnet`.** It is different from the
  implementer, per Decision 3, and equally accurate here.
- **The `out_of_scope` false positive supports the plan** making
  `out_of_scope` informational: `tick.sh` refuses only on `none` coverage
  and weakened or deleted tests.
