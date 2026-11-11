# Plan 0000. Layered configuration loading

> **This is a worked example, not a blank form.** `/plan` writes real plans in
> this shape. Delete this file once you have a real one.
>
> Three rules it exists to demonstrate:
>
> 1. **Every task names the invariant it discharges and how that is verified.**
>    "Add config loading" is a wish. `discharges: INV-5 (Test)` plus `make test
>    PKG=./internal/config ARGS='-run TestLoadPrecedence'` is a task. The
>    command alone says how someone checked and never what the check had to
>    establish. If you cannot name either, the item is still design work — move
>    it back to `docs/design/`.
> 2. **Tasks are grouped into waves, and a wave is a parallelism claim.**
>    Everything in one wave runs at once, in its own worktree. See
>    "Independence" below for what makes that claim true.
> 3. **A ticked box carries an evidence line.** `/build` appends an
>    `### Evidence` block to each wave as it finishes it: one line per task,
>    naming every ID the task discharges, the command, and the exit code the
>    command actually returned. Wave 1 below shows the shape — including a
>    `Test`-method task's two exit codes, `redgreen`'s and the command's own.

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
      discharges: INV-1 (Inspection)
      → Inspection: `internal/config/config.go` — the defaults live in
      `defaults() Config`, not in package-level variables, and the file names
      neither `os.Getenv` nor `os.Exit`. Mechanical floor: `make test
      PKG=./internal/config ARGS='-run TestDefaults'`

- [x] **Parse the config file.** `loadFile(path) (Config, error)`, unknown keys
      rejected. Table test covering: missing file (not an error), malformed
      TOML, unknown key, happy path.
      owns: `internal/config/file.go`, `internal/config/file_test.go`
      discharges: INV-2 (Test)
      → `make test PKG=./internal/config ARGS='-run TestLoadFile'`

### Evidence

- INV-1 (Inspection) · `make test PKG=./internal/config ARGS='-run TestDefaults'` · exit 0
- INV-2 (Test) · `make redgreen PKG=./internal/config ARGS='-run TestLoadFile'` · exit 0, red (build) · then `make test PKG=./internal/config ARGS='-run TestLoadFile'` · exit 0

## Wave 2 — the env layer

- [ ] **Overlay environment variables.** `applyEnv(Config, func(string) string)`,
      prefix `APPNAME_`. Test drives it with a map-backed lookup, never the
      real environment.
      owns: `internal/config/env.go`, `internal/config/env_test.go`
      discharges: INV-4 (Inspection)
      → Inspection: `internal/config/env.go` — every secret-bearing field is
      populated here and nowhere in the file layer. Mechanical floor: `make
      test PKG=./internal/config ARGS='-run TestApplyEnv'`

## Wave 3 — assembly

Sequential: both tasks write `load.go`, and the second needs the first's
`Load` to exist.

- [ ] **Overlay flags and assemble `Load`.** Precedence: defaults → file → env
      → flags. The precedence test is the one that matters: set the same key at
      all four layers and assert the flag wins.
      owns: `internal/config/load.go`, `internal/config/load_test.go`
      discharges: INV-5 (Test)
      → `make test PKG=./internal/config ARGS='-run TestLoadPrecedence'`

- [ ] **Validate inside `Load`.** Reject empty required fields and
      out-of-range values with an error naming the offending key.
      owns: `internal/config/load.go`, `internal/config/validate_test.go`
      discharges: INV-3 (Test)
      → `make test PKG=./internal/config ARGS='-run TestLoadValidation'`

## Wave 4 — integration and dependency

- [ ] **Wire into `main`.** `run()` calls `config.Load(args, os.Getenv)` and
      passes the struct onward. A bad config exits non-zero with the key named.
      owns: `cmd/APPNAME/main.go`, `cmd/APPNAME/main_test.go`
      discharges: INV-2 (Test)
      → `make test PKG=./cmd/APPNAME`

- [ ] **Add the TOML dependency properly.** `go get` a parser that decodes
      strictly — INV-2's error is a property of the parser, so a lenient one
      makes that invariant unprovable — then `make deps` to re-vendor. Confirm
      the hermetic build still works offline.
      owns: `go.mod`, `go.sum`, `vendor/`
      discharges: INV-2 (Test)
      → `make check`

## Wave 5 — close out

- [ ] **Strengthen the tests against mutation.** Every survivor is a line the
      tests execute but do not assert on.
      owns: `internal/config/*_test.go`
      discharges: INV-5 (Test)
      → `make mutate PKG=./internal/config`

- [ ] **Document it.** Config precedence and the `APPNAME_` prefix into
      `README.md`; "never read `os.Getenv` outside `internal/config`" into
      `CLAUDE.md`. Set the design record's status to `accepted`.
      owns: `README.md`, `CLAUDE.md`, `docs/design/0000-*.md`
      discharges: INV-1 (Inspection)
      → Inspection: `README.md` states the precedence order and the `APPNAME_`
      prefix; `CLAUDE.md` carries "never read `os.Getenv` outside
      `internal/config`", which is the standing rule INV-1 becomes once the
      code exists; the record's status reads `accepted`. Mechanical floor:
      `grep -q 'os.Getenv' CLAUDE.md && grep -q APPNAME_ README.md`

## Notes

- The dependency arrives in wave 4 on purpose: everything before it is
  testable with the standard library, so the vendored tree changes once, in a
  commit that touches nothing else.
- Waves 1 and 3 are the instructive contrast. Wave 1's two tasks share a
  package and still parallelise, because they own different files and declare
  different things. Wave 3's two tasks both write `load.go`, so they cannot —
  and no amount of worktree isolation changes that.
- The `discharges:` lines are what make the pair traceable in both directions:
  every `Test`-method invariant in record 0000 is picked up by some task here,
  and no task cites an ID the record does not define. The `Inspection` tasks
  name the file and the property rather than a command, and still give a
  mechanical floor — a grep cannot settle "no package-level variables", but it
  can prove the artifact was written at all.
- Wave 1's `### Evidence` block is what a ticked wave looks like once `/build`
  has closed it. Three things it shows. Every ID the two tasks `discharges:`
  appears. The `Inspection` task's line carries its mechanical floor's exit
  code, because a tickable task always has a command even when the command
  cannot settle the invariant — a green floor proves the artifact exists and
  never that the property holds. And the `Test` task's line carries **two**
  exit codes: `make redgreen` ran first and reported `red (build)`, so the
  test demonstrably failed against the pre-change tree before it passed
  against this one. Waves 2 to 5 have no block because nothing in them is
  ticked yet.
- These two lines are illustrative, like the ticked boxes above them and like
  the `internal/config/` code this template does not contain. The example
  teaches a shape; it has never claimed to be a record of work.
- Kept out of scope: live config reload on SIGHUP. Wants its own design
  record — it turns `Config` from a value into shared mutable state.
