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

        version = "0.1.0";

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
              ".gopath"
              ".idea"
              ".vscode"
              "bin"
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
                go test -race ./...
                touch "$out"
              '';
        };

        devShells.default = pkgs.mkShell {
          packages = [
            go
            pkgs.gopls # editor / LSP
            pkgs.gotools # goimports, etc.
            pkgs.go-tools # staticcheck
            pkgs.golangci-lint
            pkgs.delve
            pkgs.gnumake
            pkgs.nixfmt
            pkgs.jq # the PostToolUse hook parses its stdin with it
            pkgs.gcc # cgo, and `go test -race` refuses to build without a cc
          ];

          # $PWD is not known at eval time, so this has to be a shellHook.
          shellHook = ''
            export GOPATH="$PWD/.gopath"
            export GOCACHE="$PWD/.gocache"
            export PATH="$GOPATH/bin:$PATH"
          '';
        };

        formatter = pkgs.nixfmt;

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
