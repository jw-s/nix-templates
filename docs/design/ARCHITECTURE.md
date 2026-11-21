# nix-templates — architecture

Last reviewed: 2026-11-18 · Decisions: [index](README.md)

## Purpose

nix-templates is a registry of project templates that ship their own agentic
scaffolding — a check command, a pinned toolchain, and written-down design and
plan artifacts — to whoever stamps a new project from them. This document
describes the registry itself: the `flake.nix` that exposes the templates, the
handful of POSIX shell tools (`bootstrap`, `rebase`, `redgreen`) each template
ships, and the fixture suites and `.claude/` harness this repo uses to develop
all of that, which is a separate, smaller instance of the same idea applied to
itself.

## Context

| | |
| --- | --- |
| **In** | `nix flake init -t`, `nix run .#bootstrap`, `nix run .#rebase` — all invoked by a human or agent working on some other project |
| **Out** | a stamped project tree, or an unstaged three-way merge in one |
| **External** | none. The root flake takes no inputs on purpose — see Quality goals — so there is nothing upstream of this repo to track. |

## Quality goals

At most five, ordered, each falsifiable.

| | goal | how it constrains design |
| --- | --- | --- |
| 1 | **`nix flake init -t` stays instant** | the root `flake.nix` has no inputs; nothing here may require nixpkgs, including this repo's own `checks` output, which does not exist |
| 2 | **A stamped project and this repo can drift and reconverge** | `.template.json` records provenance; `make rebase` three-way-merges later template changes without clobbering local edits |
| 3 | **A script change is not trusted until a fixture proves it** | `test/redgreen/` and `test/check/` are git-based fixture suites with no dependency beyond `sh`, `git`, `mktemp` |
| 4 | **Every template is self-contained** | `templates/<name>/` carries everything it needs — its own `.claude/`, its own docs — so copying it verbatim is sufficient |

## Solution strategy

The repo is two things wearing one `flake.nix`. First, a template registry: an
`outputs.templates` attribute set, each value a path plus a `welcomeText`,
copied verbatim by `nix flake init -t` because templates cannot interpolate.
Second, this repo's own development tooling — a root `Makefile`, `scripts/`,
`docs/design/`, `docs/plans/`, and `.claude/` — which mirrors what
`templates/go/` gives a stamped Go project, adapted to what this repo actually
is: shell and Nix, with no compiler and no package manager of its own. See
[0001](0001-dogfood-the-harness.md) for why that mirroring exists and what it
deliberately does not copy verbatim.

## Structure

- **`templates/go/`** — the one shipped template. Self-contained: its own
  `CLAUDE.md`, `.claude/`, `flake.nix`, `docs/`. Nothing under here may assume
  anything about the registry that contains it, because `nix flake init -t`
  copies it out of that context entirely.
- **`test/`** — fixture suites for the shell scripts a template ships, held at
  the repo root rather than inside the template itself: `nix flake init -t`
  copies `templates/<name>/` verbatim into every stamped project, so a fixture
  suite for one of its scripts would ship forever into a tree that will never
  run it. `test/redgreen/` tests `templates/go/scripts/redgreen.sh`;
  `test/check/` tests this repo's own root `Makefile` and `scripts/arch-check.sh`.
- **`scripts/`** (root) — this repo's own tooling, as opposed to
  `templates/go/scripts/`, which ships. `arch-check.sh` here checks *this*
  document against `templates/*/`; it is deliberately not the same file as
  `templates/go/scripts/arch-check.sh`, which checks a stamped Go project's
  `ARCHITECTURE.md` against its `internal/*`.

### Deliberately not described

- _(none yet)_

## Cross-cutting concepts

| concern | approach |
| --- | --- |
| **Template rendering** | `nix flake init -t` copies files verbatim, leaving `APPNAME`/`MODULE_PATH` placeholders; `bootstrap` and `rebase` are the only two things that substitute them, and `rebase` renders both sides of its three-way merge through the same substitution before diffing, or every placeholder-bearing file looks changed. |
| **Provenance** | `.template.json` records the template revision a project was stamped from. It is written once by `bootstrap` and moved only by `rebase` — never hand-edited, for the same reason a lockfile is not. |
| **Testing strategy** | fixtures over a hermetic Nix check: `test/redgreen/` and `test/check/` need only `sh`, `git`, `mktemp`, so `nix flake init -t` against this repo never fetches nixpkgs just to find out whether `checks` is ever touched. |
| **Self-application** | this repo's own `.claude/`, `CLAUDE.md` and `Makefile` are a second, smaller instance of the pattern `templates/go/` ships — not shared files. The two drift independently on purpose; see [0001](0001-dogfood-the-harness.md). |

See `CLAUDE.md` for the full set of standing rules — this table is the
architectural subset, not a duplicate of it.

## Risks and known debt

- **No automated red/green helper for shell fixtures.** `templates/go/scripts/redgreen.sh`
  proves a Go test could have failed before trusting it green; nothing here
  does the equivalent for `test/redgreen/` or `test/check/` itself, because the
  trick it uses (reverse-apply the non-test half of a diff) depends on Go's
  `_test.go` convention to tell code from test. A `Test`-method invariant at
  the repo root is demonstrated by hand: revert, show red, reapply.
- **`make lint` has no hermetic home.** `shellcheck` is not pinned or vendored
  anywhere in this repo — doing so would mean a nixpkgs input, which
  contradicts quality goal 1 — so it is best-effort and excluded from
  `make check`, which stays deterministic across machines where it is not
  installed.
- **Only one template exists.** `scripts/arch-check.sh`, this document's
  Structure section, and the registry shape in `flake.nix` are all proven
  against exactly one entry. Adding a second template is the first real test
  of whether any of this generalizes.
- **`bootstrap.sh` and `rebase.sh` have no fixture suite.** `test/redgreen/`
  covers `redgreen.sh` only. Neither of the other two can reuse its
  reverse-apply trick — it depends on Go's `_test.go` convention to tell code
  from test, and both scripts manipulate placeholder substitution and
  three-way merges instead. The `.claude/settings.json` hooks at the repo
  root therefore do not fire on edits to either file: there is nothing yet
  for them to run.

## Decisions

The chronological log lives in [README.md](README.md) and is the authority.
Cite individual records above, next to the part of the system they explain,
rather than restating them here.
