{
  description = "APPNAME";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs =
    {
      self,
      nixpkgs,
      flake-utils,
    }:
    flake-utils.lib.eachDefaultSystem (
      system:
      let
        pkgs = nixpkgs.legacyPackages.${system};

        # Versioned builder rather than `buildGoModule.override { go = ...; }`:
        # it is the form the nixpkgs manual documents. Keep the number in sync
        # with the `go` directive in go.mod, or builds break when the nixpkgs
        # default Go lags behind what go.mod requires.
        go = pkgs.go_1_27;
        buildGoModule = pkgs.buildGo127Module;

        # nixpkgs builds gotools against the *default* Go, which lags the
        # version pinned above. That skew is not a warning you can ignore: a
        # 1.26-built `modernize` cannot parse a 1.27 source tree, so it reports
        # "package requires newer Go version", analyses nothing, and still
        # exits 0 — a check that is silently always green. Rebuilding the
        # analysers with the pinned toolchain is what makes them mean anything.
        gotools = pkgs.gotools.override { inherit buildGoModule; };

        version = "0.1.0";

        # Mutation testing is the only objective answer to "do these tests
        # assert anything?", which is the failure mode agent-written Go tests
        # hit hardest: a test that calls the function, ignores the result and
        # passes forever. It is not in nixpkgs, so it is pinned here — the
        # hashes below were resolved once, when this template was written, so
        # no project using the template ever chases a vendorHash. Bumping the
        # version means re-resolving both; `make mutate` is the only consumer.
        gomutants = buildGoModule rec {
          pname = "gomutants";
          version = "0.7.0";

          src = pkgs.fetchFromGitHub {
            owner = "gomutants";
            repo = "gomutants";
            tag = "v${version}";
            hash = "sha256-flHV4fxaKteC50QTTOxyZAn97ypz1xDEtXHf5btxB7s=";
          };

          vendorHash = "sha256-g+yaVIx4jxpAQ/+WrGKxhVeliYx7nLQe/zsGpxV4Fn4=";

          # Its own suite shells out to `go test` against fixture modules and
          # wants a module cache, so it cannot run inside the sandbox.
          doCheck = false;

          ldflags = [
            "-s"
            "-w"
            "-X"
            "main.version=${version}"
          ];

          meta = {
            description = "Mutation testing for Go";
            mainProgram = "gomutants";
          };
        };

        # Keep caches and build output out of the derivation so editing them
        # does not invalidate the build.
        src = pkgs.lib.cleanSourceWith {
          src = pkgs.lib.cleanSource ./.;
          filter =
            path: _type:
            let
              base = baseNameOf (toString path);
            in
            !(builtins.elem base [
              ".direnv"
              ".gocache"
              ".gomutants-cache.json"
              ".gopath"
              ".idea"
              ".vscode"
              "bin"
              "mutation-report.json"
              "result"
            ]);
        };

        # Shared setup for the check derivations: a writable HOME and caches,
        # and no network. GOFLAGS is deliberately unset — Go picks up a
        # committed vendor/ automatically, and -mod=vendor would break the
        # zero-dependency case where no vendor/ exists yet.
        hermeticGoEnv = ''
          export HOME="$TMPDIR"
          export GOPROXY=off
          export GOCACHE="$TMPDIR/go-cache"
          export GOLANGCI_LINT_CACHE="$TMPDIR/golangci-cache"
        '';

        # Checks run against a writable copy: golangci-lint and go both want to
        # write, and the store is read-only.
        writableSrc = ''
          cp -r ${src} src
          chmod -R u+w src
          cd src
        '';
      in
      {
        packages.default = buildGoModule {
          pname = "APPNAME";
          inherit version src;

          # vendor/ is committed, so there is no fetcher derivation and no hash
          # to churn on every dependency bump. Run `make deps` after changing
          # dependencies. See CLAUDE.md for why this trade was made.
          vendorHash = null;

          # Alternative for projects with cgo dependencies, or where a
          # case-insensitive dependency conflict makes vendorHash
          # platform-dependent. Drop the committed vendor/ if you switch.
          # proxyVendor = true;

          subPackages = [ "cmd/APPNAME" ];

          ldflags = [
            "-s"
            "-w"
            "-X"
            "MODULE_PATH/internal/version.Version=${version}"
          ];

          # Unit tests run inside the build, so `nix build` cannot produce a
          # binary whose tests are red.
          doCheck = true;

          meta = {
            description = "APPNAME";
            mainProgram = "APPNAME";
          };
        };

        # `nix flake check` is the single source of truth: the same command
        # backs the Stop hook, pre-commit, and CI.
        checks = {
          build = self.packages.${system}.default;

          lint =
            pkgs.runCommand "APPNAME-lint"
              {
                nativeBuildInputs = [
                  go
                  pkgs.golangci-lint
                ];
              }
              ''
                ${writableSrc}
                ${hermeticGoEnv}
                golangci-lint run ./...
                touch "$out"
              '';

          fmt =
            pkgs.runCommand "APPNAME-fmt"
              {
                nativeBuildInputs = [
                  go
                  pkgs.nixfmt
                ];
              }
              ''
                ${writableSrc}
                ${hermeticGoEnv}

                unformatted="$(gofmt -l . 2>/dev/null | grep -v '^vendor/' || true)"
                if [ -n "$unformatted" ]; then
                  echo "gofmt needed (run 'make fmt'):" >&2
                  echo "$unformatted" >&2
                  exit 1
                fi

                nixfmt --check ./*.nix
                touch "$out"
              '';

          # The race detector needs cgo and a C compiler, so this check is the
          # reason gcc is in the dev shell too. It only finds races that the
          # tests actually execute — evidence, not proof. See CLAUDE.md.
          #
          # -shuffle=on randomises test order within each package. It costs
          # nothing and catches the bug class where one test only passes
          # because an earlier one left package-level state behind — which is
          # exactly what gets introduced when tests are written a few at a
          # time rather than all at once.
          race =
            pkgs.runCommand "APPNAME-race"
              {
                nativeBuildInputs = [
                  go
                  pkgs.gcc
                ];
              }
              ''
                ${writableSrc}
                ${hermeticGoEnv}
                export CGO_ENABLED=1
                go test -race -shuffle=on ./...
                touch "$out"
              '';

          # Mechanically enforces most of CLAUDE.md's "Go idiom this module
          # assumes": the dead `i := i` shadow, interface{} over any, manual
          # loops that slices/maps already cover, hand-rolled min/max. It
          # exits 3 on findings, so it gates directly, and `make modernize`
          # applies the same fixes. A rule a tool can enforce does not belong
          # in prose an agent has to remember.
          modernize =
            pkgs.runCommand "APPNAME-modernize"
              {
                nativeBuildInputs = [
                  go
                  gotools
                ];
              }
              ''
                ${writableSrc}
                ${hermeticGoEnv}
                modernize ./...
                touch "$out"
              '';

          # The architecture overview is the one document that claims to
          # describe the whole system, which is exactly why it rots: nothing
          # contradicts it. This does. It no-ops when
          # docs/design/ARCHITECTURE.md is absent, so the overview stays
          # opt-in — but once it exists, drift is a failing build rather than
          # something a reader discovers months later.
          arch = pkgs.runCommand "APPNAME-arch" { } ''
            cp -r ${src} src
            cd src
            if [ -f scripts/arch-check.sh ]; then
              sh scripts/arch-check.sh
            fi
            touch "$out"
          '';

          # `make redgreen` is deliberately NOT a check here: it reverse-applies
          # the non-test half of `git diff HEAD`, runs the named test against
          # the pre-change tree, and puts it back — which mutates the working
          # tree, the one thing a hermetic check must never do. It is also
          # per-task rather than per-wave: it needs the PKG and ARGS of the
          # criterion being discharged, which is why `task-executor` calls it
          # and no hook does. Its own fixtures live in the nix-templates repo
          # at test/redgreen/, not here — they test this script for whoever
          # maintains the template, and nix flake init -t copies this whole
          # directory into every stamped project, so a fixture suite for a
          # script that project will never touch does not belong riding along.
        };

        devShells.default = pkgs.mkShell {
          packages = [
            go
            pkgs.gopls # editor / LSP
            gotools # goimports, modernize, deadcode, stress — pinned-Go build
            pkgs.go-tools # staticcheck
            pkgs.golangci-lint
            pkgs.delve
            pkgs.gnumake
            pkgs.nixfmt
            pkgs.jq # the PostToolUse hook parses its stdin with it
            pkgs.gcc # cgo, and `go test -race` refuses to build without a cc
            pkgs.git # `make mutate --changed-since` and worktree agents need it
            gomutants # make mutate
            pkgs.govulncheck # make vuln — needs network, so not a flake check
            pkgs.openspec # spec-driven changes under openspec/ — dev shell only
          ];

          # OpenSpec sends anonymous usage stats unless told not to. Off for
          # every stamped project; unset it in your own shell to opt back in.
          OPENSPEC_TELEMETRY = "0";

          # $PWD is not known at eval time, so this has to be a shellHook.
          shellHook = ''
            export GOPATH="$PWD/.gopath"
            export PATH="$GOPATH/bin:$PATH"

            # GOCACHE is deliberately *not* under $PWD. Parallel task agents
            # each get their own git worktree, and a $PWD-relative cache means
            # every one of them recompiles the standard library before its
            # first test runs — which makes parallel slower than sequential.
            # `go help cache`: "The cache is safe for concurrent invocations of
            # the go command", so one shared cache across worktrees is both
            # correct and the whole point. GOPATH stays per-tree; module mode
            # barely touches it.
            export GOCACHE="''${XDG_CACHE_HOME:-$HOME/.cache}/APPNAME-go-build"
            mkdir -p "$GOCACHE"
          '';
        };

        formatter = pkgs.nixfmt;

        # Merging the template's later changes back in:
        #
        #   nix run .#rebase -- --dry-run
        #
        # Unlike apps.bootstrap this one stays, because a template is
        # otherwise a one-shot copy and this project would be frozen at the
        # revision it was stamped from. `nix` itself is deliberately *not* in
        # runtimeInputs: fetching a flake is the host daemon's job, and a
        # second nix on PATH is a version-skew trap. scripts/rebase.sh
        # explains the three-way merge it does.
        apps.rebase = {
          type = "app";
          meta.description = "Three-way merge the template's later changes into this project";
          program = pkgs.lib.getExe (
            pkgs.writeShellApplication {
              name = "rebase";
              runtimeInputs = [
                pkgs.coreutils
                pkgs.diffutils # cmp
                pkgs.findutils
                pkgs.gawk
                pkgs.git # `git merge-file` is the merge
                pkgs.gnugrep
                pkgs.gnused
                pkgs.jq # .template.json
                pkgs.nixfmt # renders flake.nix the way bootstrap left it
              ];
              text = builtins.readFile ./scripts/rebase.sh;
            }
          );
        };

        # BOOTSTRAP-START — `nix run .#bootstrap` deletes this block and
        # scripts/bootstrap.sh once the placeholders are filled in.
        apps.bootstrap = {
          type = "app";
          meta.description = "Replace APPNAME/MODULE_PATH placeholders and vendor dependencies";
          program = pkgs.lib.getExe (
            pkgs.writeShellApplication {
              name = "bootstrap";
              runtimeInputs = [
                go
                pkgs.coreutils
                pkgs.findutils
                pkgs.gnused
                pkgs.gnugrep
                pkgs.nixfmt # re-formats flake.nix after this block is cut
              ];
              text = builtins.readFile ./scripts/bootstrap.sh;
            }
          );
        };
        # BOOTSTRAP-END
      }
    );
}
