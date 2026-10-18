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
docs/design/        what was decided and what was rejected
docs/plans/         task lists, each item carrying its verification command
```

## Checks

`make check` runs `nix flake check`, which builds the binary, runs the tests,
and runs `golangci-lint`, the race detector and format checks hermetically. It
is the same command used by CI and by the agent `Stop` hook, so there is one
definition of green.

```sh
make dev      # fast loop, no Nix
make race     # go test -race
make check    # the gate
make fmt      # rewrite Go and Nix files in place
make deps     # after any dependency change
make help     # all targets
```

`make dev` skips `golangci-lint` and the race detector, so it is a fast
approximation of `make check`, not a substitute for it.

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

See `CLAUDE.md` for the reasoning and the rest of the project conventions.
