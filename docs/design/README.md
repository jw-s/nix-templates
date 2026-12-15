# Design records

One file per decision, numbered, never renumbered, never deleted once
accepted. A decision that turned out wrong gets a new record that supersedes
it — the wrong one stays, because the reasoning that led there is the thing
that stops it being re-derived.

This index is for **this repo's own development** — the registry, its shell
tools, its fixtures, its `.claude/` harness. It has nothing to do with
`templates/go/docs/design/`, which a stamped project gets its own, independent
copy of.

## The index

Keep this table current. It is the only cheap way to answer "did we already
decide this?" — the alternative is reading every file in this directory, which
under token pressure means not checking at all and relitigating a settled
question.

| # | Decision | Status | Plan | Relationships |
| --- | --- | --- | --- | --- |
| [0001](0001-dogfood-the-harness.md) | Adopt the AI development harness for this repo's own development | accepted | [plan](../plans/0001-dogfood-the-harness.md) | — |
| [0002](0002-interactive-posttooluse-skip.md) | Skip `PostToolUse`'s `make check` for interactive sessions | accepted | [plan](../plans/0002-interactive-posttooluse-skip.md) | Relates to 0001 |
| [0003](0003-interactive-design-skill.md) | Make `/design` interactive and research-backed | accepted | [plan](../plans/0003-interactive-design-skill.md) | Refines 0001 |
| [0004](0004-hermetic-shellcheck-without-nixpkgs.md) | Give `make lint`'s `shellcheck` a hermetic, pinned home without a `nixpkgs` input | proposed | — | Relates to 0001 |
| [0005](0005-openspec-with-owned-executor.md) | Adopt OpenSpec as `templates/go`'s spec format, keep our own test-first executor | accepted | [plan](../plans/0005-openspec-with-owned-executor.md) | Relates to 0001, 0003 |

## Is there an overall design document?

Yes — [ARCHITECTURE.md](ARCHITECTURE.md), and it is the single entry point.
Read it, then follow its links here.

Four places architecture lives, each holding what only it can hold:

| | holds | kept honest by |
| --- | --- | --- |
| [ARCHITECTURE.md](ARCHITECTURE.md) | purpose, context, quality goals, cross-cutting concepts, known debt | `make arch` |
| these records | one decision each, with what lost | this index |
| `CLAUDE.md` | standing rules that apply to every change | review |
| `flake.nix` + `templates/*/` | the actual template layout | `scripts/arch-check.sh` |

The division that matters: **the overview holds what the tree cannot say.**
Purpose, the constraints that shaped the thing, how a concern is handled
everywhere. It must not hold a directory listing, because `ls templates/` and
the tree itself hold that accurately and a prose copy is wrong within a month.

### What stops it rotting

An overview rots because nothing contradicts it. `make arch` does — it runs
`scripts/arch-check.sh`, which verifies:

1. every `templates/*` path the document names still exists,
2. every top-level `templates/*` directory is mentioned somewhere,
3. every design record it links is really there.

It no-ops when `ARCHITECTURE.md` is absent, so the overview is opt-in. Delete
the file if you do not want one.

## Relationships between records

A record names its relationships in the header line, by number. Four are worth
having; resist adding more, because a vocabulary nobody can remember gets used
inconsistently and then means nothing.

| | meaning |
| --- | --- |
| `Supersedes NNNN` / `Superseded by NNNN` | this replaces that decision. Always write both sides. |
| `Refines NNNN` | that decision stands; this one settles a question inside it. |
| `Constrains NNNN` | this one limits the options that one may take later. |
| `Relates to NNNN` | relevant context, no dependency. The default when unsure. |

`Refines` is the one that answers "do I write a new record or extend the old
one?" Extend only while it is still `proposed`. Once accepted it is immutable,
so a follow-on decision is a new record that refines it.

### There is no `depguard` equivalent here

A stamped `templates/go` project can turn a dependency-direction rule into an
enforced `golangci-lint` `depguard` rule. This repo has no analogous enforcement
tool — four shell scripts and a `flake.nix` have no import graph for a linter
to police. An invariant about which script may call which, or which directory
may depend on which, stays `Inspection` or `Analysis`, and the
`invariant-auditor` agent is the check for it, same as a Go record's
non-`Test` invariants are.

## Status values

| | |
| --- | --- |
| `proposed` | written, not agreed. No plan yet. |
| `accepted` | agreed. A plan may exist and implementation may be underway. |
| `superseded by NNNN` | replaced. Keep the file; say what replaced it and why at the top. |
| `rejected` | considered and declined. Worth keeping for the same reason as superseded. |

## Conventions

- **Filename**: `NNNN-kebab-case-slug.md`, zero-padded to four digits. Next
  number is one above the highest in this directory — not the row count, since
  nothing is ever removed.
- **Scope**: one decision per record. If a record needs two "Decision"
  sections it is two records.
- **Invariants have a grammar**, because a plan task has to be able to cite
  one and a reviewer has to be able to see what would catch a violation.
  Three rules and nothing more:

  1. An **ID**: `INV-n`, assigned once and never renumbered. The plan cites the
     ID, so renumbering re-points a citation at a different requirement
     without changing a character of the plan.
  2. One **[EARS](https://alistairmavin.com/ears/) pattern**, with `SHALL` or
     `SHALL NOT`: `The <system> SHALL` (ubiquitous), `WHEN <trigger>`
     (event-driven), `WHILE <state>` (state-driven), `WHERE <feature>`
     (optional), `IF <trigger> THEN` (unwanted behaviour). One behaviour each —
     exactly one modal per invariant. EARS is a grammar with no runtime —
     nothing to install, and nothing that can drift out of sync because
     nothing executes it.
  3. One **verification method**, in parentheses at the end: **Test**,
     **Inspection**, **Analysis** or **Demonstration**. This is the honest slot
     for a check that is not a command, and it tells `/plan` whether the
     task's proof is an exit code or a report.

  **At least one invariant per record is compositional**: method `Test`,
  naming two or more of the record's other IDs on a single path. Per-task
  criteria only ever check features in isolation, and composed pass rates fall
  away from feature-level ones as a system grows.

  ```markdown
  - **INV-1** WHEN `test/redgreen/run-fixtures.sh` reports a failed fixture,
    `make check` SHALL exit non-zero. (Test)
  - **INV-2** WHEN `docs/design/ARCHITECTURE.md` drifts from the tree,
    `make check` SHALL exit non-zero. (Test)
  - **INV-3** WHEN both of the above hold in the same run, `make check` SHALL
    report both failures. (Test, composes INV-1 and INV-2)
  ```

  Nothing automated checks the *shape* of an invariant bullet — that a record
  has an ID, an EARS pattern and a method at all. `invariant-auditor` is the
  check for that, same as it is in `templates/go`.
- **A ticked plan task carries evidence, not just a tick.** `/build` appends an
  `### Evidence` block to each wave as it closes it: one line per task naming
  every ID the task discharges, the command, and the `exit <n>` the command
  actually returned.
- **Rejected alternatives is the section that earns its keep.** A record
  without it does not prevent anything; it just restates the tree in prose.
- **Prior art is optional**, present only when `/design`'s research step
  actually ran (see [0003](0003-interactive-design-skill.md)) — `invariant-auditor`
  and any future tooling that enumerates expected headings must not treat it
  as required on every record.
- **One to two pages, and that is a ceiling.** The bar for inclusion is whether
  the decision affects structure, dependencies, or externally-visible
  behaviour. More detail is not safer — stacking structural mandates into one
  document measurably degrades how reliably any single one is honoured.
- **Name one entry point**, not a full listing. For a shell script that is its
  invocation line; for `flake.nix` that is the one output attribute the
  decision concerns. No `data-model.md`, no `contracts/` directory.
- **Do not restate `CLAUDE.md`.** Standing rules that apply to every change
  live there. This directory is for what is specific to one decision.
- Implementation detail belongs in the plan, not here.
- Editing a record by hand is normal and expected. The file is the
  specification; a requirement that only ever existed in a conversation is one
  the next session will not find.
