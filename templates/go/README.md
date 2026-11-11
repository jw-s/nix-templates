# APPNAME

## Quick start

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
docs/design/        ARCHITECTURE.md + numbered decision records, indexed
docs/plans/         waves of tasks, each citing the INV it discharges and how
.claude/skills/     /architecture, /design, /plan, /build, /harden
.claude/agents/     one agent per quality signal
.template.json      which template revision this was stamped from
```

## Working on it

```
/architecture <idea>   -> docs/design/ARCHITECTURE.md  what the system is for (rare)
/design <what>         -> docs/design/NNNN-*.md        the decision, and what lost
/plan NNNN             -> docs/plans/NNNN-*.md         waves of verifiable tasks
/build NNNN                                            executes, parallel per wave
/harden                                                is it actually any good?
```

`ARCHITECTURE.md` is the single entry point — read it first, then follow its
links. `make arch` fails the build when it stops describing the real tree, so
it stays worth reading. Run `/architecture` once at the start; after that,
amendments arrive as the last task of a plan.

Each stops where the next begins, which is the point: a design implemented in
the same breath never got reviewed, and a green gate tells you the code works,
not that the tests are worth anything.

Plans group tasks into **waves**. Everything in a wave runs at once, each task
in its own git worktree, which is only safe because every task declares the
files it `owns:`. Across waves it is sequential.

Small changes do not need any of this. Use it when the change is big enough
that you would otherwise lose track.

## Checks

`make check` runs `nix flake check`, which builds the binary, runs the tests,
and runs `golangci-lint`, the race detector and format checks hermetically. It
is the same command used by CI and by the agent `Stop` hook, so there is one
definition of green.

`make redgreen` is not in it, and cannot be: it writes to the working tree,
which a sandbox building from a copied tree must never do. It runs in the dev
shell, called by `task-executor` before a `Test`-method task's own command.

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
