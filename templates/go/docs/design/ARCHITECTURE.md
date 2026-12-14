# APPNAME — architecture

> **This is a worked example.** Replace the content; keep the headings. `make
> arch` checks it against the tree, so it fails until the package names here
> are real. Delete the file if you do not want an overview — the check no-ops
> when it is absent.
>
> **What this document is for:** the things the code cannot tell you. Purpose,
> the constraints that shaped it, how concerns cut across packages, and what is
> known to be wrong. It is the single entry point — read this, then follow the
> links.
>
> **What it must not contain:** a package list, type definitions, or a
> dependency graph. `go list ./...`, `go doc ./...` and the compiler already
> hold those, they hold them accurately, and a second copy here would be wrong
> within a month. Group and explain packages; do not enumerate them.

Last reviewed: 2026-10-18 · Specs: [openspec/specs/](../../openspec/specs/)

## Purpose

One paragraph: what this binary does, and for whom. If you cannot write it
without listing features, the scope is not settled yet.

APPNAME is a command-line tool that does one job well. It reads configuration,
performs its work, and reports results on stdout with diagnostics on stderr, so
it composes in a shell pipeline.

## Context

What APPNAME talks to, and what talks to it. Everything crossing this boundary
is something you do not control and must therefore validate or tolerate failing.

| | |
| --- | --- |
| **In** | command-line flags, environment, config file, stdin |
| **Out** | stdout (results), stderr (diagnostics), exit code |
| **External** | none yet. Add each one here as it arrives — this row is what tells a reader where the risk lives. |

## Quality goals

At most five, ordered, each one falsifiable. These are the goals that are
allowed to override convenience; if everything is a goal then nothing is.

| | goal | how it constrains design |
| --- | --- | --- |
| 1 | **Hermetic and reproducible builds** | `vendor/` is committed, `nix build` works offline, version stamped at link time |
| 2 | **Fails fast and loudly** | configuration is validated once at startup, not at first use |
| 3 | **Composable** | results on stdout, diagnostics on stderr, meaningful exit codes |

## Solution strategy

The shape, in a paragraph, and the one or two choices that produced it.

A thin `cmd/APPNAME` handles flags, wiring and exit codes only. Everything else
lives under `internal/`, which is compiler-enforced private, so the public
surface of this module is deliberately empty — nothing here is a library and
nothing external can depend on its internals. `run()` holds what `main()` would
otherwise do, minus the exit, so tests drive the whole program without a
process boundary.

## Structure

Group packages into layers and state the rule each layer obeys. **Do not list
every package** — name the groups, and let `go doc ./...` give the inventory.

- **`cmd/APPNAME`** — the entry point. Flags, wiring, exit codes. No logic.
- **`internal/version`** — build metadata, stamped by `ldflags`. Depends on
  nothing, so anything may depend on it.

Dependency rules that are *enforced*, not merely intended, belong in
`.golangci.yml` as `depguard` rules citing the requirement that decided them. A rule
stated only here is a rule that is already decaying.

### Deliberately not described

Packages too minor to document, listed so `make arch` stays green without
weakening the check. Keep this short; a long list means the structure section
is avoiding its job.

- _(none yet)_

## Cross-cutting concepts

How a concern is handled everywhere, so each feature does not re-decide it.
This section is the one that saves the most time — most "how do we do X here?"
questions should be answerable from it.

| concern | approach |
| --- | --- |
| **Errors** | wrapped with `%w`, inspected with `errors.Is`/`errors.As`. Lowercase, no trailing punctuation, because they get embedded. Never compared as strings. |
| **Configuration** | loaded once, validated once, passed as a value. Nothing reads the environment outside its loader. |
| **Concurrency** | ownership handed off over channels in preference to shared memory. Every mutex has a comment naming the fields it guards. |
| **Context** | first parameter, never a struct field. `t.Context()` in tests. |

See `CLAUDE.md` for the full set of standing rules — this table is the
architectural subset, not a duplicate of it.

## Risks and known debt

What a reader should be warned about. An empty section here is almost always
dishonest rather than accurate.

- _(none recorded yet)_

## Requirements and changes

Current behaviour lives in [openspec/specs/](../../openspec/specs/) and is the
authority; a change in progress lives in `openspec/changes/` until it is
archived into those specs. There is no separate decision log. Cite individual
requirements above, next to the part of the system they explain, rather than
restating them here — a second copy drifts from the first.
