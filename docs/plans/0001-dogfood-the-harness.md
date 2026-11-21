# Plan 0001. Adopt the AI development harness for this repo's own development

Design: [0001](../design/0001-dogfood-the-harness.md) — every plan links
exactly one design record.

## Independence

A task may sit in the same wave as another only if **both** hold:

- **Disjoint files.** The `owns:` list is the contract.
- **Disjoint declarations.** Not applicable in the same way it is for Go
  structs here — the closest analogue is two tasks both editing the same
  hook's guard clause in `.claude/settings.json`, which is why that file is
  owned by one task only.

This plan is built sequentially, one task at a time, not dispatched to
parallel `task-executor` worktrees. Every wave below has either one task or
tasks whose files never overlap, but the work is small enough in total that
splitting it across worktrees would cost more in merge bookkeeping than it
saves — "a lone task in a wave does not need an agent" generalizes here to
"a short plan does not need worktrees." Future plans against this repo's own
tooling should still use `/build`'s normal dispatch once a wave has more than
one genuinely independent task.

## Wave 1 — the gate itself

- [x] **Build `scripts/arch-check.sh`, the root `Makefile`, and the fixture
      suite that proves both.** `make check` runs `test/redgreen`,
      `test/check`, and `arch-check` unconditionally — never short-circuited on
      the first failure.
      owns: `scripts/arch-check.sh`, `Makefile`, `test/check/run-fixtures.sh`
      discharges: INV-1, INV-2, INV-5 (Test); INV-3 (Inspection)
      → `sh test/check/run-fixtures.sh`; Inspection: `Makefile`,
      `scripts/arch-check.sh`, `test/check/run-fixtures.sh` and
      `test/redgreen/run-fixtures.sh` invoke no `nix`, `go`, `curl`, or `wget`
      command — only `sh`, `git`, `mktemp`, `grep`, `sed`, `cp`, `mkdir`,
      `printf`. A bare substring grep for `nix `/`go ` is not the mechanical
      floor here, because both strings occur inside comments and the path
      `templates/go` — it would flag the very prose that explains the
      absence. Mechanical floor, which strips comment lines first: `for f in
      Makefile scripts/arch-check.sh test/check/run-fixtures.sh
      test/redgreen/run-fixtures.sh; do grep -vE '^\s*#' "$f" | grep -En
      '(^|[;|&\`$(]|\s)(nix|go|curl|wget)\s'; done`

- [x] **Write the real `docs/design/ARCHITECTURE.md`.** Not a worked example —
      the actual overview for this repo, naming `templates/go` and linking this
      record.
      owns: `docs/design/ARCHITECTURE.md`
      discharges: INV-2 (Demonstration)
      → `make arch` against the real tree.

### Evidence

- INV-1, INV-2, INV-5 (Test) · `sh test/check/run-fixtures.sh` · exit 0, 7 fixtures pass (`all-green`, `redgreen-fails`, `arch-missing`, `arch-unmentioned`, `arch-deep-file-mention`, `both-fail`, `no-architecture-doc`) — the fifth was added after the regex bug below was found, and red-green proven against the pre-fix script before being trusted
- INV-3 (Inspection) · read all four files; no line outside a comment invokes `nix`, `go`, `curl`, or `wget` · mechanical floor (comment-stripped grep, see task) · exit 1 (no matches)
- INV-2 (Demonstration) · `make arch` · exit 0

## Wave 2 — the harness that uses the gate

- [x] **Write root `.claude/skills/{architecture,design,plan,build,harden}/SKILL.md`**,
      adapted from `templates/go/.claude/skills/*`: no `go list`, no
      `make redgreen`, no `golangci.yml`/`depguard` section. `harden` names
      only `invariant-auditor` and `template-reviewer`, with a line on why
      `test-strengthener` and `race-prover` are permanently absent rather than
      situationally skipped.
      owns: `.claude/skills/architecture/SKILL.md`, `.claude/skills/design/SKILL.md`, `.claude/skills/plan/SKILL.md`, `.claude/skills/build/SKILL.md`, `.claude/skills/harden/SKILL.md`
      discharges: INV-6 (Inspection)
      → Inspection: none of the five files instructs the reader to *run*
      `go test`, `golangci-lint`, `make redgreen`, `make mutate`, or
      `make stress` — three do mention one of those phrases, explaining what
      is absent and why, which INV-6 explicitly permits. A floor asserting
      zero matches would be wrong on this file set by design, same lesson as
      Wave 1's regex bug: the mechanical floor here is `grep -rl
      'go test\|golangci-lint\|make redgreen\|make mutate\|make stress'
      .claude/skills/*/SKILL.md`, read by a human to confirm every hit is
      explanatory, not asserted against a fixed count.

- [x] **Write root `.claude/agents/{task-executor,invariant-auditor,template-reviewer}.md`.**
      `task-executor` runs `make check` directly (no `make dev`/`make check`
      split — there is no expensive Nix build at the root to avoid running
      four times concurrently). `template-reviewer` reviews the contract
      `templates/*/` exposes downstream: placeholders, `welcomeText`,
      `.template.json`'s schema, `bootstrap`/`rebase` behaviour against their
      own doc comments.
      owns: `.claude/agents/task-executor.md`, `.claude/agents/invariant-auditor.md`, `.claude/agents/template-reviewer.md`
      discharges: INV-6 (Inspection)
      → Inspection: none of the three files instructs the reader to *run*
      `go test`, `golangci-lint`, `make redgreen`, `make mutate`, or
      `make stress` — `task-executor.md` mentions `make redgreen` once,
      explaining there is no equivalent here, which INV-6 permits. Mechanical
      floor: `grep -rl 'go test\|golangci-lint\|make redgreen\|make mutate\|make stress'
      .claude/agents/*.md`, read by a human, not asserted against a fixed
      count.

- [x] **Write root `.claude/settings.json`.** `PostToolUse`/`SubagentStop`/`Stop`
      hooks guarded to the exact paths the gate covers; same
      `stop_hook_active`/`asyncRewake`/`permission_mode` structure as
      `templates/go/.claude/settings.json`, ported rather than copied since the
      guard clause's path list differs.
      owns: `.claude/settings.json`
      discharges: INV-4 (Inspection)
      → Inspection: the `Stop` and `SubagentStop` hook commands' `git diff
      --quiet HEAD --` clause lists exactly `test/redgreen`, `test/check`,
      `templates/go/scripts/redgreen.sh`, `scripts/arch-check.sh`, `Makefile`,
      `docs/design/ARCHITECTURE.md` and exits 0 before running `make check`
      when none differ. Mechanical floor: `jq -e '.hooks.Stop,.hooks.SubagentStop' .claude/settings.json >/dev/null`.

- [x] **Write root `CLAUDE.md`, symlink `AGENTS.md` to it.** Golden path table,
      commands, rules not obvious from the tree, references — same shape as
      `templates/go/CLAUDE.md`, Go-specific content replaced throughout.
      owns: `CLAUDE.md`, `AGENTS.md`
      discharges: INV-6 (Inspection)
      → Inspection: `CLAUDE.md` contains no `go test`, `golangci-lint`,
      `make redgreen`, `make mutate`, or `make stress` as an instruction to
      run, and `AGENTS.md` is a symlink to it. Mechanical floor:
      `[ "$(readlink AGENTS.md)" = CLAUDE.md ]`.

### Evidence

- INV-6 (Inspection) · `grep -rl 'go test\|golangci-lint\|make redgreen\|make mutate\|make stress' .claude/skills/*/SKILL.md` · exit 0, hits in `design`, `plan`, `harden` — all three read and confirmed explanatory, none an instruction to run
- INV-6 (Inspection) · `grep -rl 'go test\|golangci-lint\|make redgreen\|make mutate\|make stress' .claude/agents/*.md` · exit 0, hit in `task-executor.md` — read and confirmed explanatory
- INV-4 (Inspection) · `jq -e '.hooks.Stop,.hooks.SubagentStop' .claude/settings.json >/dev/null` · exit 0; guard clause lists exactly the six paths named in the task, confirmed by reading `.claude/settings.json`
- INV-6 (Inspection) · `grep -c 'go test\|golangci-lint\|make redgreen\|make mutate\|make stress' CLAUDE.md` · exit 1 (no matches); `[ "$(readlink AGENTS.md)" = CLAUDE.md ]` · exit 0

## Wave 3 — close out

- [x] **Point `README.md` at the new golden path.** A short "Developing this
      repo" section linking `CLAUDE.md`, so a reader of the existing
      `## templates/go` section also finds the equivalent for the registry
      itself.
      owns: `README.md`
      discharges: none — documentation cross-link, not a new invariant.
      → Inspection: `README.md` links `CLAUDE.md`.

- [x] **Run the full gate once over everything this plan touched.**
      owns: none
      discharges: INV-1, INV-2, INV-3, INV-5 (Test/Inspection, re-confirmed)
      → `make check`

### Evidence

- none (Inspection) · `grep -q 'CLAUDE.md' README.md` · exit 0
- INV-1, INV-2, INV-5 (Test) · `make check` · exit 0 (11 `test/redgreen` fixtures pass, 7 `test/check` fixtures pass, `scripts/arch-check.sh` clean)

## Notes

- **Wave 1's second task caught a real bug in the first.** The initial
  `scripts/arch-check.sh` matched `templates/[A-Za-z0-9_][A-Za-z0-9_/-]*` —
  deep, not top-level — so once `ARCHITECTURE.md` existed and mentioned a
  specific file (`templates/go/scripts/redgreen.sh` in the Risks section),
  the pattern captured up to the last allowed character, the `.` in `.sh`
  stopped it, and it existence-checked the truncated path `templates/go/scripts/redgreen`,
  which was never going to exist. `make check` failed on the very first run
  against real content, not synthetic fixtures — the synthetic fixtures in
  Wave 1's first task only ever used `templates/go`/`templates/rust`, bare,
  so they could not have caught this. Fixed by narrowing the pattern to
  `templates/[A-Za-z0-9_-]\+` (one segment), matching what rule 1 actually
  needs to check — the same top-level granularity rule 2 already uses. The
  general lesson, not just this one bug: a synthetic fixture suite proves the
  mechanism works on the inputs it was given, not on the first real document
  that uses it differently.
- This plan is its own bootstrap: `/plan` ordinarily runs after `/design`,
  against an existing `.claude/skills/plan/SKILL.md`. That file does not exist
  at the root until Wave 2 writes it, so this plan and record 0001 were
  authored directly rather than through the skill they describe. Every plan
  after this one should go through `/design` → `/plan` → `/build` for real.
- Wave 1 already ran before this plan was written down, which is why its box
  is ticked with evidence attached rather than open. The append-only rule
  still holds from here forward: nothing later in this plan gets ticked
  without a command and the exit code it actually returned.
- Kept out of scope: a second template to prove `scripts/arch-check.sh`
  generalizes (`ARCHITECTURE.md`'s Risks section notes this). Wants its own
  design record once there is a second template to point it at.
