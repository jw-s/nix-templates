---
name: design
description: Start a feature by writing its design record — the problem, the chosen approach, the rejected alternatives and why. Use at the start of any non-trivial change, before writing code.
argument-hint: [what you want to build]
allowed-tools: Bash(cat *) Bash(sed *) Bash(echo *)
license: MIT
---

Write a design record for: **$ARGUMENTS**

A record is one decision. If you were handed two, say so and write the first.

## 1. Check it is not already decided

Existing records:

```!
cat docs/design/README.md 2>/dev/null | sed -n '/^| #/,/^$/p' || echo "(no index yet)"
```

If one already covers this, stop and say which. Reopening a settled decision
is the specific failure this directory exists to prevent. If a record is close
but wrong *now*, the move is a new record that supersedes it — never an edit
that erases the old reasoning.

## 2. Ask only what you cannot work out

Read `docs/design/ARCHITECTURE.md` first if it exists — it holds the purpose,
the quality goals and the cross-cutting concepts, and a decision that
contradicts one of those is a bigger conversation than a single record. If it
does not exist and this decision is about the shape of the whole system rather
than one part of it, say so and offer `/architecture` instead.

Then read `CLAUDE.md` and the code this touches. Then ask the user **at most
three questions**, and only where the answer changes the *design* rather than
the implementation.

- Good: "should bad config fail at startup, or at first use?"
- Bad: "what should I call the struct?"

If nothing is genuinely open, skip this and state what you assumed instead.

## 3. Write it

The next number is one above the highest in `docs/design/`, zero-padded to
four. Write `docs/design/NNNN-<kebab-slug>.md` with the headings from
`docs/design/0000-example-configuration-loading.md`:

- **Problem** — what is wrong today, concretely. Not "we need X".
- **Decision** — the approach, plus the one entry point or type signature that
  pins it down.
- **Invariants** — what must stay true. These become the tests, so write them
  in a grammar a plan task can cite. Three rules, and nothing more:

  1. An **ID**, `INV-n`, assigned once and never renumbered. A plan task cites
     the ID, so renumbering re-points the citation at a different requirement
     without changing a character of the plan.
  2. One **[EARS](https://alistairmavin.com/ears/) pattern**: `The <system>
     SHALL` (ubiquitous), `WHEN <trigger>` (event-driven), `WHILE <state>`
     (state-driven), `WHERE <feature>` (optional), `IF <trigger> THEN`
     (unwanted behaviour). One behaviour each, and the modal is `SHALL` or
     `SHALL NOT` — capitalised, because the pattern being visible at a glance
     is the whole point of a constrained grammar. Exactly one modal per
     invariant: a bullet asserting two things is discharged by a task that
     tested either, so the citation stops being a claim. Two behaviours are
     two invariants — give the second its own ID.
  3. One **verification method**, in parentheses at the end: **Test**,
     **Inspection**, **Analysis** or **Demonstration**. This is what tells
     `/plan` whether the task's proof is a command or a judgement, and it is
     the honest slot for a check that is not a command.

  At least one invariant is **compositional**: method `Test`, naming two or
  more of the record's other IDs on one path. Per-feature criteria only ever
  check features in isolation, and the gap between feature-level and composed
  pass rates is the dominant failure at systems scale — one measured system
  passed 100% of feature-level tests and 35% of composed ones. Nothing else in
  the record asks for a path that crosses two invariants.

  ```markdown
  - **INV-1** WHEN the config file contains an unknown key, Load SHALL return
    an error naming that key. (Test)
  - **INV-2** Load SHALL NOT read process state — no `os.Getenv`, no
    `os.Exit`, no package-level variables. (Inspection)
  - **INV-3** WHEN the same key is set at all four layers, Load SHALL return
    the flag value, with INV-1 validation already applied and no INV-2 process
    read. (Test, composes INV-1 and INV-2)
  ```

  See `docs/design/README.md`'s Conventions section for why this format
  exists and what it deliberately leaves unenforced.
- **Rejected alternatives** — at least two, each with the reason it lost. This
  is the section that earns the record its keep; without it a record just
  restates the code in prose.
- **Consequences** — what this makes harder, and what now has to stay in sync.

Keep it under a page, two at the outside. A record nobody rereads is worth
nothing, and length is what stops people rereading. More detail is not safer:
piling structural mandates into one document measurably degrades how reliably
an agent honours any of them, because it starts dropping constraints silently
rather than reporting that it cannot hold them all.

### Where detail belongs

Three tiers. Putting something in the wrong one is the most common way these
records go bad.

| | holds | example |
| --- | --- | --- |
| `CLAUDE.md` | standing rules that apply to **every** feature | errors wrap with `%w`; context is the first parameter; zero values work |
| this record | the one or two signatures that pin **this** decision | `func Load(args []string, env func(string) string) (Config, error)` |
| the code | everything else | every struct field, every error string |

**Do not write a `data-model.md`, a `contracts/` directory, or a field-by-field
type listing.** In Go the typed contract *is* the code: duplicating `type
Config struct` into prose creates two copies of one truth, and only one of them
is compiler-checked. `go doc` already renders the contract, and the
`api-reviewer` agent already reads it.

Name **one** entry point or signature — the one that makes the decision
concrete. Not all of them.

Equally, do not restate what `CLAUDE.md` already says. A record that re-derives
the house style is spending the reader's attention on nothing. And do not write
an architecture overview: in a single Go module the component structure is
`internal/`, and `go doc ./...` renders it.

### Relationships

The header line carries them, by number: `Supersedes`, `Superseded by`,
`Refines`, `Constrains`, `Relates to`. Write `—` when there are none, so the
absence is deliberate rather than forgotten. When you supersede a record,
**edit the old one's header too** — a one-way link rots.

### Invariants about dependency direction become lint rules

If an invariant says one package must not import another, say so in the record
*and* propose the `depguard` rule for `.golangci.yml`, citing this record's
number in its `desc`. `make check` then fails naming the decision. Do not
propose rules for things Go already enforces: a `main` package is not
importable, and import cycles are a compile error.

## 4. Register it

Add a row to the table in `docs/design/README.md`, status `proposed`. Leave the
Plan column empty — `/plan` fills it in.

Then decide whether this record changes the **overview**, and say which:

- **New or changed cross-cutting concept**, a new external system, a new
  quality goal, or a new layer — `docs/design/ARCHITECTURE.md` needs amending.
  Do not amend it now; it belongs in the plan's last wave, after the code
  exists and you know what you actually built. Note it in the record's
  Consequences so `/plan` picks it up.
- **A decision inside one existing part** — the overview is unaffected. Say so
  explicitly; "no overview change" is useful information, not a non-answer.

The overview is the single entry point, so a decision that changes the system
and does not reach it leaves the entry point lying.

## 5. Check it is ready to plan against

All five must hold. If one does not, say which and fix it before offering
`/plan`:

1. **Every invariant has an ID, an EARS pattern and a method, and at least one
   is compositional.** The method is the part that bites: if you cannot say
   whether Test, Inspection, Analysis or Demonstration settles it, you cannot
   name the assertion that would catch a violation either. Invariants that read
   as adjectives — "fast", "clean", "robust" — take no method, which is exactly
   why they are wishes and `/plan` cannot turn one into a task.
2. **At least two rejected alternatives, each with the reason it lost.**
3. **One entry point or signature is named.** Without it `/plan` has to invent
   the decomposition, and it will group the waves wrong.
4. **No open question remains that would move a task boundary.** Questions that
   only affect how code is written are fine to leave open; ones that change
   what the tasks *are* must be closed first.
5. **Under two pages.**

## Then stop

Say what you wrote, note anything you deliberately left to the code, then offer
`/plan NNNN`. Do **not** write code and do not write the plan: a design
implemented in the same breath never got reviewed, which defeats the point of
writing it down.

**The file is the source of truth, not this conversation.** Expect the user to
edit the record by hand before planning — that is a normal part of the flow and
often faster than another round of chat. Requirements that arrive later by
conversation and never reach the file are how implementations drift away from
the design they claim to follow, so anything agreed after this point belongs in
the record before `/build` runs.
