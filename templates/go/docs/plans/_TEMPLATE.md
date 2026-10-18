# Plan: configuration loading

> **This is a worked example, not a blank form.** Copy it to
> `docs/plans/<feature>.md` and replace the content. Delete this file once you
> have a real plan.
>
> The rule this example exists to demonstrate: **every task carries the command
> that proves it is done.** "Add config loading" is a wish. `make test
> PKG=./internal/config ARGS='-run TestLoadPrecedence'` is a task. If you cannot
> name the command, the item is still design work — move it back to
> `docs/design/`.

Design: [docs/design/_TEMPLATE.md](../design/_TEMPLATE.md) — the matching worked
example. A real plan links the real design doc; every plan must link one.
Owner: whoever picks it up · one task per session, commit at every green state.

## Tasks

- [x] **Define `Config` and its defaults** in `internal/config/config.go`.
      Struct plus `defaults() Config`. No parsing yet.
      → `make test PKG=./internal/config ARGS='-run TestDefaults'`

- [x] **Parse the config file.** `loadFile(path) (Config, error)`, unknown keys
      rejected. Table test covering: missing file (not an error), malformed TOML,
      unknown key, happy path.
      → `make test PKG=./internal/config ARGS='-run TestLoadFile'`

- [ ] **Overlay environment variables.** `applyEnv(Config, func(string) string)`,
      prefix `APPNAME_`. Test drives it with a map-backed lookup, never the real
      environment.
      → `make test PKG=./internal/config ARGS='-run TestApplyEnv'`

- [ ] **Overlay flags and assemble `Load`.** Precedence: defaults → file → env →
      flags. The precedence test is the one that matters: set the same key at all
      four layers and assert the flag wins.
      → `make test PKG=./internal/config ARGS='-run TestLoadPrecedence'`

- [ ] **Validate inside `Load`.** Reject empty required fields and out-of-range
      values with an error naming the offending key.
      → `make test PKG=./internal/config ARGS='-run TestLoadValidation'`

- [ ] **Wire into `main`.** `run()` calls `config.Load(args, os.Getenv)` and
      passes the struct onward. A bad config exits non-zero with the key named.
      → `make test PKG=./cmd/APPNAME`

- [ ] **Add the TOML dependency properly.** `go get` the parser, then `make deps`
      to re-vendor. Confirm the hermetic build still works offline.
      → `make check`

- [ ] **Document it.** Config precedence and the `APPNAME_` prefix into
      `README.md`; "never read `os.Getenv` outside `internal/config`" into
      `CLAUDE.md`.
      → review by eye; no command

## Notes

- Dependency arrives in the second-to-last task on purpose: everything before it
  is testable with the standard library, so the vendored tree changes once, in a
  commit that touches nothing else.
- Kept out of scope: live config reload on SIGHUP. Wants its own design doc —
  it turns `Config` from a value into shared mutable state.
