# Migrating older projects

For projects stamped from an early revision of `templates/go`. A project
stamped today needs none of this: `make rebase` is enough, as the
[README](../README.md#rebase-merging-later-template-changes-into-an-existing-project)
describes.

## Projects stamped before `rebase` existed

There is no `.template.json` and no rebase app in such a project. Re-running
`nix flake init -t github:jw-s/nix-templates#go`
stamps in only what is missing, including `.template.json` and
`scripts/rebase.sh`. Check `git status` and delete any starter file you do not
want, such as `cmd/APPNAME/`, then:

```sh
git add -A && git commit -m "add template provenance"   # rebase needs a clean tree
bash scripts/rebase.sh --from <the rev you started from> --dry-run
```

The merge brings `flake.nix` and the `Makefile` forward with it, so the app and
`make rebase` exist from then on. `--from` is needed only that first time.

## Migrating across 0005: `/design` and `/plan` become OpenSpec

Rebasing onto a revision that includes
[0005](design/0005-openspec-with-owned-executor.md) is a deliberate
breaking change to the golden path, not a merge to smooth over:

- **Removed upstream:** `.claude/skills/design/`, `.claude/skills/plan/`,
  `docs/design/README.md` and the `0000` example record and plan. Rebase
  deletes each one the project never modified, and keeps any it did.
- **Changed meaning:** `/build` takes an OpenSpec change id
  (`openspec/changes/<id>/`), not a plan number, and ticks groups only
  through `scripts/tick.sh`. `/harden` audits a change's requirements and
  scenarios, not `INV-n` lines.
- **New tool:** `make check` now also runs `openspec validate --all --strict`,
  from `pkgs.openspec` in the dev shell. After the rebase, `direnv reload` (or
  re-enter `nix develop`). If the shell then fails to evaluate, the project's
  `flake.lock` pins a nixpkgs older than `openspec`: run `make update`.
  Until then `make check` is red and says so.

Your own `docs/design/NNNN-*.md` records and `docs/plans/NNNN-*.md` plans are
never touched — they are yours, not the template's. **Finish any plan already
in flight before rebasing**: the old `/build NNNN` is what executes it, and
after the rebase it is gone. If you have already rebased, either `git restore`
the old `.claude/skills/build/` from before the rebase commit long enough to
finish, or rewrite the remaining waves as an OpenSpec change
(`/opsx:propose`, one `## N.` group per wave) and `/build` that. Keep the old
records as history; there is no tool that converts them.
