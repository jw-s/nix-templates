# Plan 0000. Layered configuration loading

> **This is a worked example, not a blank form.** `/plan` writes real plans in
> this shape. Delete this file once you have a real one.
>
> Two rules it exists to demonstrate:
>
> 1. **Every task carries the command that proves it is done.** "Add config
>    loading" is a wish. `make test PKG=./internal/config
>    ARGS='-run TestLoadPrecedence'` is a task. If you cannot name the command,
>    the item is still design work — move it back to `docs/design/`.
> 2. **Tasks are grouped into waves, and a wave is a parallelism claim.**
>    Everything in one wave runs at once, in its own worktree. See
>    "Independence" below for what makes that claim true.

Design: [0000](../design/0000-example-configuration-loading.md) — every plan
links exactly one design record.

## Independence

A task may sit in the same wave as another only if **both** hold:

- **Disjoint files.** The `owns:` list is the contract. Two tasks that write
  the same file are sequential, full stop.
- **Disjoint declarations.** Two tasks adding fields to the same struct, cases
  to the same switch, or methods to the same type are *not* independent even
  in separate files — they conflict when the worktrees merge, and the conflict
  surfaces at integration where it is most expensive. Same package is fine;
  same declaration is not.

When in doubt, sequence it. A wrongly-parallel wave costs a merge conflict and
a re-run; a wrongly-sequential one costs a few minutes.

## Wave 1 — the two halves of the file layer

Nothing here reads anything the other writes.

- [x] **Define `Config` and its defaults.** Struct plus `defaults() Config`.
      No parsing yet.
      owns: `internal/config/config.go`, `internal/config/config_test.go`
      → `make test PKG=./internal/config ARGS='-run TestDefaults'`

- [x] **Parse the config file.** `loadFile(path) (Config, error)`, unknown keys
      rejected. Table test covering: missing file (not an error), malformed
      TOML, unknown key, happy path.
      owns: `internal/config/file.go`, `internal/config/file_test.go`
      → `make test PKG=./internal/config ARGS='-run TestLoadFile'`

## Wave 2 — the env layer

- [ ] **Overlay environment variables.** `applyEnv(Config, func(string) string)`,
      prefix `APPNAME_`. Test drives it with a map-backed lookup, never the
      real environment.
      owns: `internal/config/env.go`, `internal/config/env_test.go`
      → `make test PKG=./internal/config ARGS='-run TestApplyEnv'`

## Wave 3 — assembly

Sequential: both tasks write `load.go`, and the second needs the first's
`Load` to exist.

- [ ] **Overlay flags and assemble `Load`.** Precedence: defaults → file → env
      → flags. The precedence test is the one that matters: set the same key at
      all four layers and assert the flag wins.
      owns: `internal/config/load.go`, `internal/config/load_test.go`
      → `make test PKG=./internal/config ARGS='-run TestLoadPrecedence'`

- [ ] **Validate inside `Load`.** Reject empty required fields and
      out-of-range values with an error naming the offending key.
      owns: `internal/config/load.go`, `internal/config/validate_test.go`
      → `make test PKG=./internal/config ARGS='-run TestLoadValidation'`

## Wave 4 — integration and dependency

- [ ] **Wire into `main`.** `run()` calls `config.Load(args, os.Getenv)` and
      passes the struct onward. A bad config exits non-zero with the key named.
      owns: `cmd/APPNAME/main.go`, `cmd/APPNAME/main_test.go`
      → `make test PKG=./cmd/APPNAME`

- [ ] **Add the TOML dependency properly.** `go get` the parser, then
      `make deps` to re-vendor. Confirm the hermetic build still works offline.
      owns: `go.mod`, `go.sum`, `vendor/`
      → `make check`

## Wave 5 — close out

- [ ] **Strengthen the tests against mutation.** Every survivor is a line the
      tests execute but do not assert on.
      owns: `internal/config/*_test.go`
      → `make mutate PKG=./internal/config`

- [ ] **Document it.** Config precedence and the `APPNAME_` prefix into
      `README.md`; "never read `os.Getenv` outside `internal/config`" into
      `CLAUDE.md`. Set the design record's status to `accepted`.
      owns: `README.md`, `CLAUDE.md`, `docs/design/0000-*.md`
      → review by eye; no command

## Notes

- The dependency arrives in wave 4 on purpose: everything before it is
  testable with the standard library, so the vendored tree changes once, in a
  commit that touches nothing else.
- Waves 1 and 3 are the instructive contrast. Wave 1's two tasks share a
  package and still parallelise, because they own different files and declare
  different things. Wave 3's two tasks both write `load.go`, so they cannot —
  and no amount of worktree isolation changes that.
- Kept out of scope: live config reload on SIGHUP. Wants its own design
  record — it turns `Config` from a value into shared mutable state.
