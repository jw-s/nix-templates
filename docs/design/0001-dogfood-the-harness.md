# 0001. Adopt the AI development harness for this repo's own development

Status: accepted · Date: 2026-11-18 · Plan:
[0001](../plans/0001-dogfood-the-harness.md) · Relates to: —

## Problem

`templates/go/` ships a full AI harness to whoever stamps a project from
it — `.claude/skills` for `/architecture`, `/design`, `/plan`, `/build`,
`/harden`, four quality agents, hooks that gate a session on a green
`make check`, and `docs/design`/`docs/plans` to write decisions down in. The
repo that builds and maintains that harness has none of it. Changes to
`bootstrap.sh`, `rebase.sh`, `redgreen.sh`, `flake.nix`'s template registry, or
the fixture suites that exercise them get made ad hoc: no recorded design
decision, no task-level verification command, nothing that stops a session
from ending over a broken fixture. That is exactly the gap this repo exists to
close for its downstream users, left unclosed for itself.

## Decision

Mirror the golden path at the repo root, adapted to what this repo actually
is — shell and Nix, no compiler, no test runner beyond the hand-rolled
`test/redgreen/` fixture suite — rather than copied verbatim from
`templates/go/`. The one entry point that pins the decision down is the gate
itself:

```
make check   # ≡  sh test/redgreen/run-fixtures.sh ; sh test/check/run-fixtures.sh ; sh scripts/arch-check.sh
```

run with every half unconditionally, never short-circuited on the first
failure (INV-5). Three agents instead of four — `task-executor`,
`invariant-auditor`, and a new `template-reviewer` in place of `api-reviewer`
— because the two dropped from `templates/go/.claude/agents/`
(`test-strengthener`, `race-prover`) answer questions that do not exist here:
there is no mutation tool for shell and nothing here runs two goroutines
against each other.

## Invariants

- **INV-1** WHEN `test/redgreen/run-fixtures.sh` reports a failed fixture,
  `make check` SHALL exit non-zero. (Test)
- **INV-2** WHEN `docs/design/ARCHITECTURE.md` names a `templates/*` path that
  does not exist, or omits a top-level `templates/*` directory that does,
  `make check` SHALL exit non-zero. (Test)
- **INV-3** `make check`, `make test`, and `make arch` SHALL NOT invoke `nix`,
  `go`, or any network-accessing command — only `sh`, `git`, `mktemp`, and
  POSIX text tools. This is quality goal 1 in `ARCHITECTURE.md` made testable:
  a gate that can silently acquire a nixpkgs dependency is the exact cost
  `nix flake init -t` already refuses to pay. (Inspection)
- **INV-4** The `Stop` and `SubagentStop` hooks in `.claude/settings.json`
  SHALL skip running `make check` WHEN no file under `test/redgreen/`,
  `test/check/`, `templates/go/scripts/redgreen.sh`, `scripts/arch-check.sh`,
  `Makefile`, or `docs/design/ARCHITECTURE.md` differs from `HEAD`. A
  markdown-only or templates/go-internal turn should not pay for a gate that
  cannot have gone red. (Inspection)
- **INV-5** WHEN both INV-1's and INV-2's trigger conditions hold in the same
  run, `make check` SHALL still exit non-zero and report both failures — a fix
  to one half SHALL NOT mask a break in the other. (Test, composes INV-1 and
  INV-2)
- **INV-6** The root `.claude/skills/*/SKILL.md` and `.claude/agents/*.md`
  SHALL NOT instruct the reader to run a command that does not exist at the
  repo root — `go test`, `golangci-lint`, `make redgreen`, `make mutate`,
  `make stress` are all `templates/go`-only. Mentioning their absence to
  explain what root tasks do instead is not an instruction to run them, and is
  not what this invariant forbids. (Inspection)

## Rejected alternatives

**Reuse `templates/go/.claude/` verbatim at the root** (copy or symlink). Its
hooks shell out to `make quick`/`make dev`, and its agents assume `go test`,
`golangci-lint`, `gomutants` — none of which exist outside `templates/go/`. A
symlinked `settings.json` would fail the moment an edit happens anywhere else
in the tree, closed by the same `jq`/`make` existence check the Go template
uses but with nothing on the other side of it to run.

**A root-level Nix devShell or `checks` output**, to get `shellcheck`
hermetically instead of best-effort. Rejected on the repo's own stated
principle in `README.md`: a `checks` output needs a `nixpkgs` input, and that
input gets fetched on every `nix flake init -t` against this repo regardless
of whether `checks` is ever touched — the exact cost the `test/redgreen`
fixture suite already refuses to pay, applied to a gate that runs on every
edit.

**Fold `make lint` into `make check`.** `shellcheck` is not pinned or vendored
anywhere in this repo, so there is no way to guarantee it is present without
the previous alternative's cost. Making the gate depend on a possibly-absent
tool breaks INV-3's premise that `make check` behaves identically on every
machine; `lint` stays separate and best-effort, same reasoning as
`templates/go`'s `make vuln`.

**Skills only, no agents.** The real gap was the two Go-specific *quality*
agents that have no analogue here (mutation testing, concurrency proof), not
agents as a category. `task-executor` and `invariant-auditor` both still earn
their keep at the root: one runs a plan task in its own worktree, the other
closes the loop between this very record and the code.

## Consequences

- `scripts/arch-check.sh` and the root `Makefile` are deliberately-divergent
  siblings of `templates/go/scripts/arch-check.sh` and `templates/go`'s own
  `Makefile`, not shared files — see `ARCHITECTURE.md`'s "self-application"
  row. A change to one's reasoning does not propagate to the other; each
  drifts on its own.
- `.claude/settings.json` at the root now requires `make` and `jq` on a
  contributor's `PATH`, with no Nix devShell here to provide them — the same
  assumption `test/redgreen/run-fixtures.sh` already makes about `sh`, `git`,
  and `mktemp`.
- There is no automated red/green helper for a shell fixture, unlike
  `redgreen.sh` for Go — `/plan` and `/build` at the root say so and ask for a
  manual revert-observe-reapply instead.
- Adding a second template is the first real test of whether
  `scripts/arch-check.sh`'s `templates/*` rule generalizes beyond one entry.
- Future non-trivial changes to this repo's own tooling go through
  `/design` → `/plan` → `/build` from here on — this record and its plan are
  the first real exercise of that loop at the root, not a worked example to be
  deleted once a "real" one exists.
