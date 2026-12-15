---
name: design
description: Start a change to this repo's own tooling by writing its design record — the problem, the chosen approach, the rejected alternatives and why. Use at the start of any non-trivial change to the registry, the shell scripts, or the fixtures — before writing code.
argument-hint: [what you want to build]
allowed-tools: Bash(cat *) Bash(sed *) Bash(echo *) WebSearch WebFetch
license: MIT
---

Write a design record for: **$ARGUMENTS**

A record is one decision. If you were handed two, say so and write the first.

**Scope note:** this is for a decision about this repo's own development —
`flake.nix`'s template registry, `scripts/`, `test/`, or the `.claude/`
harness at the root — including what `templates/go/` ships, as 0005 was. A
stamped `templates/go` project has no `/design`: since
[0005](../../../docs/design/0005-openspec-with-owned-executor.md) it records
its own changes as stock OpenSpec changes under `openspec/changes/`, which
are separate from and independent of this repo's index.

## 1. Check it is not already decided

Existing records:

```!
cat docs/design/README.md 2>/dev/null | sed -n '/^| #/,/^$/p' || echo "(no index yet)"
```

If one already covers this, stop and say which. If a record is close but
wrong *now*, write a new record that supersedes it — never an edit that erases
the old reasoning.

## 2. Hone in via real dialogue

Read `docs/design/ARCHITECTURE.md` first if it exists. If it does not exist
and this decision is about the shape of the whole system rather than one
script or one template, say so and offer `/architecture` instead.

Then read `CLAUDE.md` and the scripts this touches. Then ask the user
**one question at a time** — never a batch. Let the last answer shape the
next question, and keep going only while a further answer would still
change the *design* rather than the implementation — the same test this
skill has always applied per question, now applied round over round.
There is **no fixed upper bound** on the number of rounds: stop when a
further question would no longer move the design, not before.

If nothing is genuinely open, skip this and state what you assumed instead.

## 2.5. Judge, then maybe research

Before step 3 drafts the Decision section, state in one sentence whether
this problem is one other projects commonly face — a format choice, a
sync/merge strategy, a CLI UX pattern — or narrow and internal-only — a
hook's own skip condition, a repo-specific grep quirk. Say this judgment to
the user every time, including when it is "skipping research, because —".

Only when the problem is the former does a research pass run: use
`WebSearch`/`WebFetch` to see how other projects have solved it, and carry
what you find into step 3's Prior art section. When the problem is narrow or
internal-only, skip the research pass and move straight to step 3.

## 3. Write it

The next number is one above the highest in `docs/design/`, zero-padded to
four. Write `docs/design/NNNN-<kebab-slug>.md` with the headings from
[0001](../../docs/design/0001-dogfood-the-harness.md):

- **Problem** — what is wrong today, concretely.
- **Decision** — the approach, plus the one entry point that pins it down: a
  script's invocation line, a `Makefile` target's signature, or the one
  `flake.nix` output attribute the decision concerns. There is no
  compiler-checked contract here to point at instead — a shell script's
  "signature" is its usage line and its exit codes, and naming it is what a
  Go record's type signature would otherwise do. When step 2.5's research
  pass was skipped, open this section with that one-sentence judgment
  ("skipping research, because —") — the record must carry the judgment
  either way, and Decision is where it lands when there is no Prior art
  section to carry it instead.
- **Prior art** — optional; present only when step 2.5's research pass ran.
  Opens with that pass's one-sentence judgment (why this is a problem other
  projects commonly face), then what the search found, and whether the
  record followed or departed from it. Omit the heading entirely when
  research was skipped — do not write it in as "skipped".
- **Invariants** — what must stay true. The grammar is the same one
  `docs/design/README.md`'s Conventions section describes, and it does not
  care what language the system is written in:

  1. An **ID**, `INV-n`, assigned once and never renumbered.
  2. One **[EARS](https://alistairmavin.com/ears/) pattern**: `The <system>
     SHALL` (ubiquitous), `WHEN <trigger>` (event-driven), `WHILE <state>`
     (state-driven), `WHERE <feature>` (optional), `IF <trigger> THEN`
     (unwanted behaviour). One behaviour each, modal `SHALL` or `SHALL NOT`.
  3. One **verification method** in parentheses: **Test**, **Inspection**,
     **Analysis** or **Demonstration**.

  At least one invariant is **compositional**: method `Test`, naming two or
  more of the record's other IDs on a single path.

  ```markdown
  - **INV-1** WHEN `test/redgreen/run-fixtures.sh` reports a failed fixture,
    `make check` SHALL exit non-zero. (Test)
  - **INV-2** `bootstrap.sh` SHALL NOT leave `.template.json`'s `rev` field
    null after a successful run. (Inspection)
  - **INV-3** WHEN both of the above hold in the same run, `make check` SHALL
    report both failures. (Test, composes INV-1 and INV-2)
  ```
- **Rejected alternatives** — at least two, each with the reason it lost.
- **Consequences** — what this makes harder, and what now has to stay in
  sync.

Keep it under a page, two at the outside.

### Where detail belongs

| | holds | example |
| --- | --- | --- |
| `CLAUDE.md` | standing rules that apply to every change | `.template.json` is provenance, never hand-edited |
| this record | the one entry point that pins **this** decision down | `sh scripts/arch-check.sh`'s exit-0-when-absent contract |
| the code | everything else | every grep pattern, every error message |

Equally, do not restate what `CLAUDE.md` already says.

### Relationships

The header line carries them, by number: `Supersedes`, `Superseded by`,
`Refines`, `Constrains`, `Relates to`. Write `—` when there are none.

### Invariants about which script may call which stay prose

`templates/go` can turn a dependency-direction invariant into a `golangci-lint`
`depguard` rule. There is no equivalent tool here — four shell scripts and a
`flake.nix` have no import graph for a linter to police. Such an invariant
stays `Inspection`, and `invariant-auditor` is the check for it.

## 4. Register it

Add a row to the table in `docs/design/README.md`, status `proposed`. Leave
the Plan column empty — `/plan` fills it in.

Decide whether this record changes the **overview**, and say which. If it
does, note it in the record's Consequences so `/plan` puts the amendment in
the last wave — after the code exists.

## 5. Check it is ready to plan against

All five must hold, same as `templates/go`'s version of this skill:

1. Every invariant has an ID, an EARS pattern and a method, and at least one
   is compositional.
2. At least two rejected alternatives, each with the reason it lost.
3. One entry point is named.
4. No open question remains that would move a task boundary.
5. Under two pages.

## Then stop

Say what you wrote, note anything deliberately left to the code, then offer
`/plan NNNN`. Do not write code and do not write the plan.

**The file is the source of truth, not this conversation.**
