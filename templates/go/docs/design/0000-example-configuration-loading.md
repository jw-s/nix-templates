# 0000. Layered configuration loading

> **This is a worked example, not a blank form.** `/design` writes real records
> in this shape; this one exists so you can see the shape before running it.
> Delete this file and its index row once you have a real record — a stale
> example is worse than none.
>
> The section that earns its keep is **Rejected alternatives**. Without it, the
> next session (or the next agent, with no memory of this one) re-opens a
> settled question and you pay for the decision twice.
>
> Note what this record does **not** contain: the fields of `Config`, the env
> var names, the error strings. One signature pins the decision; the rest is
> the code's job. In Go the typed contract *is* the code, so a prose copy of a
> struct is a second version of one truth where only the first is
> compiler-checked. Under two pages is the target, and it is a ceiling rather
> than a coincidence.

Status: example · Date: 2026-10-14 · Plan:
[0000](../plans/0000-example-configuration-loading.md) · Relates to: —

<!--
The header carries the record's relationships, by number: Supersedes,
Superseded by, Refines, Constrains, Relates to. See docs/design/README.md.
A real record with no relationships writes "—" rather than omitting the field,
so the absence is a statement rather than an oversight.
-->


## Problem

APPNAME needs configuration from three places with a defined precedence: a
config file for defaults that live in version control, environment variables for
deployment-specific values, and flags for one-off overrides during debugging.

Today everything is a flag, so deploying means a 400-character command line and
secrets show up in `ps` output.

## Decision

Load in this order, each layer overriding the previous:

1. Struct defaults in `internal/config`
2. `config.toml`, if present (path from `-config`, default `./config.toml`)
3. Environment variables, prefixed `APPNAME_`
4. Flags

`internal/config` exposes exactly one entry point:

```go
func Load(args []string, env func(string) string) (Config, error)
```

`main` calls it once and passes the result down. Nothing else reads `os.Getenv`.

## Invariants

Each one carries an ID a plan task can cite, one EARS pattern, and the method
that settles it — the grammar `docs/design/README.md`'s Conventions section
describes. INV-5 is the compositional one: the only invariant here that asks
for a path crossing two of the others.

- **INV-1** `Load` SHALL NOT read process state — no `os.Getenv`, no
  `os.Exit`, no package-level variables. Tests drive it with a fake `env` and
  an explicit `args` slice. (Inspection)
- **INV-2** WHEN the config file contains an unknown key, `Load` SHALL return
  an error naming that key. A typo in a deployment config fails loudly at
  startup rather than silently falling back to a default. (Test)
- **INV-3** `Load` SHALL validate `Config` before returning it, so that no
  downstream code re-checks a field for a zero value. (Test)
- **INV-4** A secret SHALL be read from the environment only, never from the
  config file. The file is in version control; the environment is not.
  (Inspection)
- **INV-5** WHEN the same key is set at all four layers, `Load` SHALL return
  the flag value, with INV-2's unknown-key rejection and INV-3's validation
  already applied. (Test, composes INV-2 and INV-3)

## Rejected alternatives

**Viper.** Covers all of this, but brings a large dependency tree and makes
precedence implicit — the order lives in library behaviour rather than in our
code. With `vendor/` committed, dependency weight is also repo weight. The
layering here is about forty lines.

**Flags only, with a wrapper script.** Keeps the code unchanged but moves
configuration into shell, where it cannot be validated or tested, and leaves
secrets visible in the process list. Rejected on the secrets point alone.

**Environment variables only (twelve-factor).** Simplest to implement and fine
for deployment, but there is nowhere to record defaults in version control, so
every environment re-states the full set and they drift apart.

**Loading config lazily at each use site.** Avoids threading a struct through the
call graph, but then startup no longer fails on bad config — it fails later, in
whichever request first touches the bad value. Fail fast is worth the plumbing.

## Consequences

- `internal/config` becomes a dependency of nearly everything. Keep it free of
  imports from the rest of the module so it cannot create a cycle.
- Adding a config field means touching three places: the struct, the env
  mapping, and the flag set. A test enumerating all three keeps them in sync.
- A TOML parser is the first external dependency, so `make deps` and the
  committed `vendor/` tree both get exercised for real.
