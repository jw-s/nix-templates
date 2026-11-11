# Design records

One file per decision, numbered, never renumbered, never deleted once
accepted. A decision that turned out wrong gets a new record that supersedes
it — the wrong one stays, because the reasoning that led there is the thing
that stops it being re-derived.

## The index

Keep this table current. It is the only cheap way to answer "did we already
decide this?" — the alternative is reading every file in this directory, which
under token pressure means not checking at all and relitigating a settled
question.

| # | Decision | Status | Plan | Relationships |
| --- | --- | --- | --- | --- |
| [0000](0000-example-configuration-loading.md) | Layered configuration loading | example | [plan](../plans/0000-example-configuration-loading.md) | — |

## Is there an overall design document?

Yes — [ARCHITECTURE.md](ARCHITECTURE.md), and it is the single entry point.
Read it, then follow its links here.

Five places architecture lives, each holding what only it can hold:

| | holds | kept honest by |
| --- | --- | --- |
| [ARCHITECTURE.md](ARCHITECTURE.md) | purpose, context, quality goals, cross-cutting concepts, known debt | `make arch` |
| these records | one decision each, with what lost | this index |
| `CLAUDE.md` | standing rules that apply to every feature | review |
| the package layout | the component structure | the compiler |
| `.golangci.yml` `depguard` | which package may import which | `make check` |

The division that matters: **the overview holds what the code cannot say.**
Purpose, the constraints that shaped the thing, how a concern is handled
everywhere. It must not hold a package list, type definitions or a dependency
graph, because `go list ./...`, `go doc ./...` and the compiler hold those
accurately and a prose copy is wrong within a month.

That is also why a diagram of the package structure is a bad idea while a
paragraph on *why the layers are these layers* is a good one. One of them the
compiler can contradict; the other it cannot.

### What stops it rotting

An overview rots because nothing contradicts it. `make arch` does — it is a
`nix flake check` check, so drift fails the build rather than waiting to
mislead someone. It verifies:

1. every package the document names still exists,
2. every top-level `internal/` package is mentioned somewhere,
3. every design record it links is really there.

It no-ops when `ARCHITECTURE.md` is absent, so the overview is opt-in. Delete
the file if you do not want one.

And the update path is a task, not a good intention: `/design` decides whether
a record changes the overview and records the answer, then `/plan` puts the
amendment in the **last** wave — after the code exists, so the document
describes what was built rather than what was hoped for.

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
so a follow-on decision is a new record that refines it — which keeps the
reasoning that led to each step recoverable, instead of flattening it into a
document that reads as if it were obvious all along.

### Component relationships are lint rules, not diagrams

When a record's invariant is about **which package may depend on which**, it
does not stay prose. Encode it as a `depguard` rule in `.golangci.yml` and cite
the record number in the rule's `desc`:

```yaml
depguard:
  rules:
    config-is-a-leaf:
      files:
        - "**/internal/config/**"
      deny:
        - pkg: MODULE_PATH
          desc: "ADR 0000: internal/config must not import the rest of the module"
```

`make check` then fails with the record number in the message, so whoever
breaks the boundary is told which decision they broke rather than being left to
discover there was one. `depguard` ships inside `golangci-lint`, so this costs
no new tool — it is commented out in `.golangci.yml`, waiting for the first
rule. An architectural rule nothing enforces is a rule that is already
decaying.

Two things Go already does for you, so do not write rules for them: a `main`
package cannot be imported at all, and import cycles are a compile error. The
boundaries worth a `depguard` rule are the ones Go permits but your design
forbids — "this package is a leaf", "only this layer may reach the database",
"nothing outside `internal/auth` may import the token parser".

## Status values

| | |
| --- | --- |
| `proposed` | written, not agreed. No plan yet. |
| `accepted` | agreed. A plan may exist and implementation may be underway. |
| `superseded by NNNN` | replaced. Keep the file; say what replaced it and why at the top. |
| `rejected` | considered and declined. Worth keeping for the same reason as superseded. |
| `example` | the shipped worked example. Delete record 0000 and this row once you have a real one. |

## Conventions

- **Filename**: `NNNN-kebab-case-slug.md`, zero-padded to four digits. Next
  number is one above the highest in this directory — not the row count, since
  nothing is ever removed.
- **Scope**: one decision per record. If a record needs two "Decision"
  sections it is two records, and splitting them now is cheaper than
  untangling a supersession later.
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
     for a check that is not a command, and it tells `/plan` whether the task's
     proof is an exit code or a report.

  **At least one invariant per record is compositional**: method `Test`, naming
  two or more of the record's other IDs on a single path. Per-task criteria
  only ever check features in isolation, and composed pass rates fall away from
  feature-level ones as a system grows — one measured system passed 100% of its
  feature-level tests and 35% of its composed ones. Nothing else in the format
  asks for a path that crosses two invariants.

  ```markdown
  - **INV-1** WHEN the config file contains an unknown key, Load SHALL return
    an error naming that key. (Test)
  - **INV-2** Load SHALL NOT read process state — no `os.Getenv`, no
    `os.Exit`, no package-level variables. (Inspection)
  - **INV-3** WHEN the same key is set at all four layers, Load SHALL return
    the flag value, with INV-1 validation already applied and no INV-2 process
    read. (Test, composes INV-1 and INV-2)
  ```

  Nothing automated checks the shape of this yet, and that is deliberate
  rather than an oversight: a checker script was tried first, at nearly a
  thousand lines across the script and its fixtures, and the format needs to
  prove it is usable by hand before it earns one. `invariant-auditor` is the
  check for now — it reads the ID and method the same way a script eventually
  would, and reports drift as a finding rather than a build failure.
- **A ticked plan task carries evidence, not just a tick.** `/build` appends an
  `### Evidence` block to each wave as it closes it: one line per task naming
  every ID the task discharges, the command, and the `exit <n>` the command
  actually returned. A tick with nothing behind it is a completion claim, and
  completion claims are the thing least worth trusting here — an audit of 516
  of them found no passing test run behind roughly a third. Plans therefore
  stop being checklists once they are built and become append-only history.
- **A `Test`-method invariant's task proves its test could have failed**
  before trusting the verification command: `make redgreen PKG=./internal/x
  ARGS='-run TestName'` reverse-applies the task's code and requires the test
  to go red against the pre-change tree, because a green command is evidence
  the command passed, not evidence the invariant holds. Not in `make check` —
  it writes to the working tree — but run by `task-executor` before every
  `Test`-method task's own command, with both exit codes going in the
  evidence line.
- **Rejected alternatives is the section that earns its keep.** A record
  without it does not prevent anything; it just restates the code in prose.
- **One to two pages, and that is a ceiling.** The bar for inclusion is whether
  the decision affects structure, dependencies, interfaces, or non-functional
  characteristics. Why a function handles an error a particular way does not
  clear it. More detail is not safer — stacking structural mandates into one
  document measurably degrades how reliably any single one is honoured.
- **Name one signature, not a type listing.** No `data-model.md`, no
  `contracts/` directory. In Go the typed contract is the code; a prose copy
  drifts, and only the code is compiler-checked. `go doc` renders the real one.
- **Do not restate `CLAUDE.md`.** Standing rules that apply to every feature
  live there. This directory is for what is specific to one decision.
- Implementation detail belongs in the plan, not here. If a line would change
  because of how the code turned out, it is a plan line.
- Editing a record by hand is normal and expected. The file is the
  specification; a requirement that only ever existed in a conversation is one
  the next session will not find.
