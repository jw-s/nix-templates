# Fill in the APPNAME / MODULE_PATH placeholders that `nix flake init -t` left
# behind, vendor dependencies, then delete itself.
#
#   nix run .#bootstrap -- github.com/you/yourproject
#
# `nix flake init` cannot interpolate — it copies files verbatim — so this is
# the step that turns the template into a project. It is exposed as a flake app
# rather than a loose script so it gets sed/go/grep from Nix, not from the host.

usage() {
  cat >&2 <<'EOF'
Usage: nix run .#bootstrap -- [--template <flake-ref>] <module-path>

  <module-path>      Go module path, e.g. github.com/you/yourproject
                     Its last element becomes the binary name.
  --template <ref>   Where this template came from, recorded in
                     .template.json so `nix run .#rebase` can merge later
                     template changes in. Default: github:jw-s/nix-templates
EOF
}

template_ref="github:jw-s/nix-templates"
module_path=""

while [ "$#" -gt 0 ]; do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    --template)
      if [ "$#" -lt 2 ]; then
        echo "bootstrap: --template needs a flake reference" >&2
        usage
        exit 2
      fi
      template_ref="$2"
      shift 2
      ;;
    --template=*)
      template_ref="${1#*=}"
      shift
      ;;
    -*)
      echo "bootstrap: unknown option $1" >&2
      usage
      exit 2
      ;;
    *)
      if [ -n "$module_path" ]; then
        echo "bootstrap: expected exactly one module path" >&2
        usage
        exit 2
      fi
      module_path="$1"
      shift
      ;;
  esac
done

if [ -z "$module_path" ]; then
  echo "bootstrap: no module path given" >&2
  usage
  exit 2
fi

module_path="${module_path%/}"
app_name="${module_path##*/}"

if ! printf '%s' "$module_path" | grep -Eq '^[A-Za-z0-9][A-Za-z0-9._~/-]*$'; then
  echo "bootstrap: '$module_path' is not a usable Go module path" >&2
  echo "bootstrap: expected something like github.com/you/yourproject" >&2
  exit 2
fi

if ! printf '%s' "$app_name" | grep -Eq '^[A-Za-z0-9][A-Za-z0-9._-]*$'; then
  echo "bootstrap: cannot derive a binary name from '$module_path'" >&2
  exit 2
fi

# Refuse to run anywhere that is not a freshly initialised template, so a
# stray invocation cannot rewrite an unrelated tree.
for required in flake.nix go.mod cmd/APPNAME; do
  if [ ! -e "$required" ]; then
    echo "bootstrap: $PWD is not a fresh template ($required is missing)" >&2
    echo "bootstrap: run this from the directory you ran 'nix flake init' in" >&2
    exit 1
  fi
done

# `nix flake init` does not overwrite existing files, so in an already-started
# repo go.mod survives with its real module path while the template's sources
# still say MODULE_PATH. Rewriting those imports to the argument would point
# them at a module that does not exist. go.mod is authoritative: take the path
# from it and let the argument decide only the binary name.
existing_module="$(sed -n 's/^module[[:space:]]\{1,\}//p' go.mod | head -1)"
if [ -n "$existing_module" ] && [ "$existing_module" != MODULE_PATH ]; then
  echo "bootstrap: go.mod already declares module '$existing_module'" >&2
  echo "bootstrap: using that as the module path; '$module_path' only names the binary" >&2
  module_path="$existing_module"
fi

printf 'bootstrap: module %s, binary %s\n' "$module_path" "$app_name"

mapfile -t files < <(
  find . \
    \( -name .git \
    -o -name vendor \
    -o -name .direnv \
    -o -name .gopath \
    -o -name .gocache \
    -o -name bin \) -prune \
    -o -type f -print
)

for file in "${files[@]}"; do
  # scripts/rebase.sh is the one file that has to keep the placeholders
  # literal: it is the code that substitutes them, in the template trees it
  # renders. Its own render step skips this path for the same reason.
  if [ "$file" = ./scripts/rebase.sh ]; then
    continue
  fi
  if grep -q -e MODULE_PATH -e APPNAME "$file"; then
    # '|' as the delimiter because module paths contain '/'.
    sed -i -e "s|MODULE_PATH|$module_path|g" -e "s|APPNAME|$app_name|g" "$file"
    printf '  rewrote %s\n' "${file#./}"
  fi
done

if [ "$app_name" != APPNAME ]; then
  mv cmd/APPNAME "cmd/$app_name"
  printf '  renamed cmd/APPNAME -> cmd/%s\n' "$app_name"
fi

# Record where this tree came from, so `nix run .#rebase` can three-way merge
# later template changes in. `nix flake init` tells the project nothing about
# its own origin — not even which flake it was — so the revision has to be
# re-resolved here. That is the revision of the template *now*, which is the
# one you just stamped from unless minutes passed in between; pass --template
# with a pinned reference if you initialised from an older one.
template_rev=""
if command -v nix >/dev/null 2>&1; then
  template_rev="$(nix flake metadata --json --refresh "$template_ref" 2>/dev/null |
    jq -r '.locked.rev // empty' || true)"
fi

jq -n \
  --arg template "$template_ref" \
  --arg rev "$template_rev" \
  --arg app_name "$app_name" \
  --arg module_path "$module_path" \
  --arg updated "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  '{
     template: $template,
     attr: "go",
     rev: (if $rev == "" then null else $rev end),
     app_name: $app_name,
     module_path: $module_path,
     updated: $updated
   }' >.template.json

if [ -n "$template_rev" ]; then
  printf '  recorded template %s at %s in .template.json\n' "$template_ref" "${template_rev:0:7}"
else
  printf '  .template.json records no revision — %s has none (dirty or local checkout).\n' "$template_ref" >&2
  printf '  nix run .#rebase will need --from <rev> the first time.\n' >&2
fi

# Remove this app from the flake, then re-format: deleting the block leaves a
# stray blank line that `checks.fmt` would reject.
sed -i '/# BOOTSTRAP-START/,/# BOOTSTRAP-END/d' flake.nix
nixfmt flake.nix
printf '  removed apps.bootstrap from flake.nix\n'

rm -f scripts/bootstrap.sh
rmdir scripts 2>/dev/null || true

# Match the dev shell: the Nix store is read-only, so Go needs writable caches,
# and GOCACHE is shared rather than $PWD-relative so parallel task agents in
# separate worktrees do not each recompile the standard library. Using the same
# path here means this step warms the cache the first `make dev` will read.
export GOPATH="$PWD/.gopath"
export GOCACHE="${XDG_CACHE_HOME:-$HOME/.cache}/$app_name-go-build"
mkdir -p "$GOCACHE"

go mod tidy
go mod vendor
printf '  vendored dependencies\n'

if [ -d .git ]; then
  git_step="git add -A && git commit -m \"add $app_name scaffolding\""
else
  git_step="git init && git add -A && git commit -m \"init $app_name\""
fi

cat <<EOF

Done. Next:

  $git_step
  direnv allow        # or: nix develop — before opening VS Code
  make check          # the gate: nix flake check + openspec validate --all --strict

Then, in an agent session:

  /architecture         once, to say what this system is for
  /opsx:propose <what>  per change: writes openspec/changes/<id>/
  /build <id>           one tasks.md group at a time (unattended: sh scripts/ralph.sh <id>)
  /harden               once every group is ticked and make check is green
  /opsx:archive <id>    merge the change's spec deltas into openspec/specs/

CLAUDE.md has the conventions; 'make help' lists every check.
EOF
