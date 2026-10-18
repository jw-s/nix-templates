---
name: design
description: Start a feature by writing its design record — the problem, the chosen approach, the rejected alternatives and why. Use at the start of any non-trivial change, before writing code.
argument-hint: [what you want to build]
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

Read `CLAUDE.md` and the code this touches first. Then ask the user **at most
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
  as things that can be checked.
- **Rejected alternatives** — at least two, each with the reason it lost. This
  is the section that earns the record its keep; without it a record just
  restates the code in prose.
- **Consequences** — what this makes harder, and what now has to stay in sync.

Keep it under a page. A record nobody rereads is worth nothing, and length is
what stops people rereading.

## 4. Register it

Add a row to the table in `docs/design/README.md`, status `proposed`. Leave the
Plan column empty — `/plan` fills it in.

## Then stop

Say what you wrote, then offer `/plan NNNN`. Do **not** write code and do not
write the plan: a design implemented in the same breath never got reviewed,
which defeats the point of writing it down.
