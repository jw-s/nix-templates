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

**No, and deliberately not.** There are three places architecture lives here,
and a fourth that would only duplicate them:

| | holds | kept honest by |
| --- | --- | --- |
| `CLAUDE.md` | standing rules that apply to every feature | review |
| these records | one decision each, with what lost | this index |
| the package layout | the component structure | the compiler |
| `.golangci.yml` `depguard` | which package may import which | `make check` |

A prose "architecture overview" would be a fifth copy of the third. In a single
Go module the component structure *is* `internal/`, `go doc ./...` renders it,
and import cycles are a compile error rather than a review comment. A diagram
of it starts drifting the first time someone adds a package.

An overview document earns its place when the system stops being one module —
several services, or a boundary a reader cannot see by running `go list`. At
that point write one, and put it at `docs/design/ARCHITECTURE.md` so it sits
next to the decisions that produced it. Until then, this index is the overview.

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
