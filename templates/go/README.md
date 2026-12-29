# APPNAME

> Replace this line with what APPNAME does and who it is for.

## Quick start

You need [Nix](https://nixos.org/download/) with flakes enabled; it provides
Go and every other tool. [direnv](https://direnv.net/) is optional.

```sh
direnv allow        # or: nix develop
make dev            # gofmt, vet, tests
make run ARGS='-version'
```

Run `direnv allow` **before** opening the project in VS Code, or at least
before opening a `.go` file. `go` exists only inside the dev shell, and the Go
extension gives up permanently if it activates before the environment is
there. `.vscode/settings.json` sets `direnv.restart.automatic` so the
extension host restarts once direnv lands, which covers the case where the
first `nix develop` has to build; the `mkhl.direnv` extension must be
installed for any of it to work.

## Build

```sh
nix build           # ./result/bin/APPNAME, version stamped
make build          # ./bin/APPNAME, fast and unstamped
```

## Layout

```
cmd/APPNAME/        thin main: flags, wiring, exit codes
internal/           all logic; compiler-enforced private
docs/design/        ARCHITECTURE.md: the whole-system view OpenSpec lacks
openspec/specs/     current truth: requirements and scenarios per capability
openspec/changes/   changes in flight: proposal, design, spec deltas, tasks.md
scripts/            tick.sh (the only thing that ticks tasks.md), ralph.sh
.claude/skills/     /architecture, /build, /harden, plus stock /opsx:* skills
.claude/agents/     one agent per quality signal
.template.json      which template revision this was stamped from
```

## Working on it

```
/architecture <idea>   -> docs/design/ARCHITECTURE.md  what the system is for (rare)
/opsx:propose <what>   -> openspec/changes/<id>/       proposal, design, spec deltas, tasks
/build <id>                                            one `## N.` group per fresh agent
/harden                                                is it actually any good?
/opsx:archive <id>     -> openspec/specs/              merge the deltas into the truth
```

`ARCHITECTURE.md` is the single entry point — read it first, then follow its
links. `make arch` fails the build when it stops describing the real tree, so
it stays worth reading. Run `/architecture` once at the start; after that,
amendments arrive as the last group of the change that needed them.

Each stops where the next begins, which is the point: a change implemented in
the same breath as it was proposed never got reviewed, and a green gate tells
you the code works, not that the tests are worth anything.

`/build` replaces stock `/opsx:apply`, which ships with OpenSpec but is not
used here. Each `## N.` group of `tasks.md` gets a fresh implementer that
commits a failing test against a stub first, then a fresh reviewer, and only
`scripts/tick.sh` ticks the group — after `make check` passes and the review
finds a test for every scenario. Groups run in order, in parallel only when
their files provably do not overlap. `sh scripts/ralph.sh <id>` is the same
loop, unattended, one `claude -p` call per group.

The OpenSpec CLI (and Node with it) comes from the dev shell. OpenSpec
upgrades — the `/opsx:*` commands and skills it generated — arrive only
through `make rebase`; do not re-run `openspec init` or `openspec update`
here. Its anonymous usage stats are off: the dev shell sets
`OPENSPEC_TELEMETRY=0`.

Small changes do not need any of this. Use it when the change is big enough
that you would otherwise lose track.

### A change, end to end

What you do at each step, and where your judgement is the input:

1. **Propose.** `/opsx:propose <what>` (or `/opsx:explore` first, if you are
   still deciding what). It writes `openspec/changes/<id>/`.
2. **Review the proposal before any code exists.** This is the cheapest
   place to be wrong. Check three things:
   - every `#### Scenario:` has a `THEN` a test could assert. One that no
     test could check will block its group later, so fix it now;
   - `design.md` records the approaches that lost, and why;
   - `tasks.md` is split into `## N.` groups that each fit one agent's
     context, each naming the requirements it satisfies and, if you want
     parallelism, the files it touches.

   `make check` validates the format. Commit the change once you agree with it.
3. **Build.** `/build <id>` runs every unticked group in order, watched. For
   a long change nobody is watching, `sh scripts/ralph.sh <id>` does the same
   loop with one fresh `claude -p` per group; `RALPH_CLAUDE_FLAGS` sets how
   much it may do unattended. To run one group, `/build <id> --group <N>`.
   Each group that succeeds leaves three commits: `red:`, the
   implementation, and `tick:`.
4. **When a group fails.** `/build` stops and prints why. `ralph.sh` exits
   `1`, or `3` if it hit its iteration cap; run it again to carry on. The
   failed group's merged commits stay on the branch and its box stays
   unticked; nothing is reset or retried for you. Read the reason, then
   choose:
   - **the code was wrong** (red gate, surviving mutant, merge conflict): run
     `/build <id> --group <N>` again;
   - **the change was wrong** (the reviewer answered `none` for a scenario
     no test can reach, or the group asks for something that does not fit):
     `/opsx:update <id>` to revise it, commit, then build again.

   Never tick a box by hand. `tick.sh` is the only thing that does, so a
   ticked box always means the evidence was there.
5. **Harden.** Once every group is ticked and `make check` is green,
   `/harden` runs mutation testing, the concurrency proof, the API review
   and a requirement audit. Act on its findings, through `/opsx:update` if
   they change the spec.
6. **Archive.** `/opsx:archive <id>` folds the deltas into `openspec/specs/`
   and moves the change under `openspec/changes/archive/`, where it stays as
   the record of why. Commit.

If the change altered the system's shape, its last group amends
`docs/design/ARCHITECTURE.md`; `make arch` fails the gate if that is missing.

## Checks

`make check` runs `nix flake check`, which builds the binary, runs the tests,
and runs `golangci-lint`, the race detector and format checks hermetically,
then `openspec validate --all --strict`; both halves always run. It is the
same command the agent `Stop` hook and `scripts/tick.sh` use, so there is one
definition of green. No CI workflow is included; when you add one, have it run
`nix develop -c make check`.

`make redgreen` is not in it, and cannot be: it writes to the working tree,
which a sandbox building from a copied tree must never do. It runs in the dev
shell, called by `task-executor` against its stub-first `red:` commit.

```sh
make dev      # fast loop, no Nix
make race     # go test -race -shuffle=on
make check    # the gate
make redgreen # would this test have failed before the change? PKG= and ARGS=
make fmt      # rewrite Go and Nix files in place
make deps     # after any dependency change
make help     # all targets
```

`make dev` skips `golangci-lint` and the race detector, so it is a fast
approximation of `make check`, not a substitute for it.

### Quality, which the gate does not cover

`make check` green means the code compiles, is formatted, is race-clean, is
modern Go and the tests pass. It does **not** mean the tests are any good.
These answer that, and are deliberately outside the gate — `mutate` takes
minutes and `vuln` needs network, which a Nix sandbox does not have:

```sh
make mutate                                   # do the tests assert anything?
make stress PKG=./internal/x ARGS='-run TestFoo'   # is this test flaky?
make modernize                                # apply the idiom rewrites
make vuln                                     # vulnerable dependencies
```

`make mutate` changes your code and checks whether any test notices. Every
surviving mutant is a line your tests execute without asserting on — which is
the single most common weakness in tests written quickly. `/harden` runs these
as a set.

## Dependencies

`vendor/` is committed and `vendorHash = null`. Adding a dependency:

```sh
go get example.com/mod@latest
make deps
```

No hash to update, and `nix build` works offline. `make deps` also *stages*
`vendor/`, `go.mod` and `go.sum`: the flake builds from the git tree, so a
vendor directory git has never seen is absent from the build entirely and the
gate fails with "inconsistent vendoring" while the tree looks correct on disk.
For the same reason `make check` stops if anything is untracked.

## Keeping up with the template

This project was stamped from a template, and `.template.json` records which
revision. That is what makes later template changes mergeable rather than lost:

```sh
make rebase ARGS='--dry-run'   # classify every file, write nothing
make rebase                    # apply it
```

A three-way merge with the recorded revision as the common ancestor, so local
edits survive and genuine collisions arrive as conflict markers. `git diff` is
the review and `git restore .` abandons the lot, so run it on a clean tree.
Generated files (`flake.lock`, `go.sum`, `vendor/`) are never merged —
`make update` and `make deps` regenerate those. `scripts/rebase.sh` documents
the rest.

See `CLAUDE.md` for the reasoning and the rest of the project conventions.
