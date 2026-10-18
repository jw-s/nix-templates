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

| # | Decision | Status | Plan |
| --- | --- | --- | --- |
| [0000](0000-example-configuration-loading.md) | Layered configuration loading | example | [plan](../plans/0000-example-configuration-loading.md) |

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
- Implementation detail belongs in the plan, not here. If a line would change
  because of how the code turned out, it is a plan line.
