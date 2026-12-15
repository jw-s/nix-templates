{
  description = "Project templates with agentic guardrails";

  # No inputs on purpose: a template-only flake needs nothing from nixpkgs,
  # so there is no lock to keep fresh and `nix flake init` stays fast.
  outputs =
    { self }:
    {
      templates = {
        go = {
          path = ./templates/go;
          description = "Go + Nix project: one check command, pinned toolchain, CLAUDE.md and hooks";
          welcomeText = ''
            # Go + Nix template

            Placeholders `APPNAME` and `MODULE_PATH` are still in the tree. Fill them in:

            ```
            nix run .#bootstrap -- github.com/you/yourproject
            ```

            That rewrites the placeholders, renames `cmd/APPNAME/`, vendors
            dependencies, records this template's revision in
            `.template.json` — which is what later lets `nix run .#rebase`
            merge template changes back in — and removes itself. Then:

            ```
            git init && git add -A && git commit -m "init"
            direnv allow          # or: nix develop
            make check
            ```

            **If you ran `nix flake init` inside an existing git repo**, run
            `git add -A` first — Nix cannot see untracked files, so
            `nix run .#bootstrap` will not find the flake otherwise.

            `make check` is the gate: `nix flake check` and
            `openspec validate --all --strict`, both always run. OpenSpec
            comes with the dev shell.

            Then, in an agent session:

            ```
            /architecture          once, to say what this system is for
            /opsx:propose <what>   per change: writes openspec/changes/<id>/
            /build <id>            one tasks.md group at a time
                                   (unattended: sh scripts/ralph.sh <id>)
            /harden                once every group is ticked and green
            /opsx:archive <id>     merges the spec deltas into openspec/specs/
            ```

            Read `CLAUDE.md` before the first agent session: it documents
            the golden path, `make dev` / `make check` / `make deps`, and
            the rules that keep `vendor/` and `flake.lock` from drifting.
          '';
        };

        default = self.templates.go;
      };
    };
}
