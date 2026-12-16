# Merge the template's later changes into this project.
#
#   nix run .#rebase -- --dry-run     # what would change
#   nix run .#rebase                  # apply it
#
# A template is a one-shot copy: `nix flake init` stamps out a tree and the two
# then drift apart forever. Everything worth having in the template afterwards
# — a tightened `golangci.yml`, a fixed hook, a new skill — has to be copied in
# by hand, which means in practice it never is.
#
# This closes that loop the same way cruft and copier do, and the mechanism is
# the standard one: a three-way merge against the template as the common
# ancestor. `.template.json` records which revision of the template this
# project was stamped from, so the two renders of it — the recorded revision
# and the target revision — bracket exactly the upstream change, and the
# project's own file is the third side. `git merge-file` does the merge per
# file, so local edits survive and genuine collisions arrive as the conflict
# markers every editor and agent already understands.
#
# "Render" matters: the template tree still says APPNAME and MODULE_PATH, so
# both sides get the same substitutions `nix run .#bootstrap` made before
# anything is compared. Without that, every file containing a placeholder looks
# like it changed.
#
# It is exposed as a flake app rather than a loose script so git, jq and nixfmt
# come from Nix. `nix` itself comes from the host — nothing else can fetch a
# flake. Run `bash scripts/rebase.sh` directly if the app is not in your
# flake.nix yet, which is the case for a project stamped before this existed.

set -euo pipefail

# This script is part of the template, so a rebase can rewrite the very file
# bash is reading — and bash reads a script incrementally, not up front, so
# that corrupts the run half way through. Re-exec from a copy outside the
# worktree. `nix run .#rebase` already executes from the store, where nothing
# can rewrite it, so this only fires for a direct `bash scripts/rebase.sh`.
if [ -z "${TEMPLATE_REBASE_REEXEC-}" ]; then
  self="$(cd "$(dirname "$0")" && pwd -P)/$(basename "$0")"
  root="$(git rev-parse --show-toplevel 2>/dev/null || true)"
  if [ -n "$root" ] && [ "${self#"$root"/}" != "$self" ]; then
    copy="$(mktemp "${TMPDIR:-/tmp}/rebase.XXXXXX")"
    cp "$self" "$copy"
    status=0
    TEMPLATE_REBASE_REEXEC=1 bash "$copy" "$@" || status=$?
    rm -f "$copy"
    exit "$status"
  fi
fi

provenance=".template.json"

usage() {
  cat >&2 <<'EOF'
Usage: nix run .#rebase -- [options]

Merges template changes made since the revision recorded in .template.json
into this project, as a three-way merge. Writes nothing you cannot undo with
`git restore .`.

  --dry-run         classify every file and write nothing
  --to <rev>        rebase onto this template commit (default: its latest)
  --from <rev>      override the recorded base commit. Needed once for a
                    project stamped before .template.json existed
  --template <ref>  flake reference to the template repo
                    (default: whatever .template.json records)
  --attr <name>     template attribute, e.g. go (default: from .template.json)
  --allow-dirty     proceed with uncommitted changes to tracked files
EOF
}

die() {
  printf 'rebase: %s\n' "$1" >&2
  exit 1
}

need() {
  [ "$2" -ge 2 ] || die "$1 needs a value"
}

dry_run=0
allow_dirty=0
to=""
from=""
template=""
attr=""

while [ "$#" -gt 0 ]; do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    --dry-run)
      dry_run=1
      shift
      ;;
    --allow-dirty)
      allow_dirty=1
      shift
      ;;
    --to)
      need "$1" "$#"
      to="$2"
      shift 2
      ;;
    --from)
      need "$1" "$#"
      from="$2"
      shift 2
      ;;
    --template)
      need "$1" "$#"
      template="$2"
      shift 2
      ;;
    --attr)
      need "$1" "$#"
      attr="$2"
      shift 2
      ;;
    *)
      printf 'rebase: unknown argument %s\n' "$1" >&2
      usage
      exit 2
      ;;
  esac
done

git rev-parse --git-dir >/dev/null 2>&1 ||
  die "not a git repository — the rebase is only reviewable and undoable inside one"

# Anchor on the directory holding the provenance file. Both entry points
# already start there — `nix run` from the flake, and `bash scripts/rebase.sh`
# from the project — so this only moves for a run from a subdirectory, and
# leaves a project that is not at the root of its repository alone.
if [ ! -f "$provenance" ] && [ -f "$(git rev-parse --show-toplevel)/$provenance" ]; then
  cd "$(git rev-parse --show-toplevel)"
fi

if [ ! -f "$provenance" ] && { [ -z "$template" ] || [ -z "$from" ]; }; then
  die "no $provenance here. If this project predates it, run
       'nix flake init -t github:jw-s/nix-templates#go' to drop the file in
       (it overwrites nothing), then pass --from <rev>. Passing both
       --template and --from works too; the file gets written either way"
fi

# A clean tree is what makes `git restore .` an undo button, which is the only
# safety net this has. Untracked files do not get in the way of that, so they
# are allowed through — unlike `make check`, which cannot see them at all.
if [ "$allow_dirty" -eq 0 ] && ! (git diff --quiet && git diff --cached --quiet); then
  die "uncommitted changes to tracked files. Commit or stash them first, so the
       merge is the only thing in the diff afterwards (or --allow-dirty)"
fi

field() {
  [ -f "$provenance" ] || return 0
  jq -r --arg k "$1" '.[$k] // empty' "$provenance"
}

[ -n "$template" ] || template="$(field template)"
[ -n "$attr" ] || attr="$(field attr)"
[ -n "$from" ] || from="$(field rev)"

# This script ships in the go template, so that is the only attribute it can
# be about unless something says otherwise.
[ -n "$attr" ] || attr=go

app_name="$(field app_name)"
module_path="$(field module_path)"

# A project stamped before `.template.json` shipped gets the file from a
# re-init with its placeholders intact. Recover both values from the tree
# rather than making the reader hand-edit JSON: go.mod is authoritative for
# the module path, and cmd/ holds exactly one binary in this layout.
if [ "$module_path" = MODULE_PATH ] || [ -z "$module_path" ]; then
  module_path="$(sed -n 's/^module[[:space:]]\{1,\}//p' go.mod 2>/dev/null | head -1)"
  [ -n "$module_path" ] || die "cannot read a module path from go.mod; set module_path in $provenance"
fi

if [ "$app_name" = APPNAME ] || [ -z "$app_name" ]; then
  app_name=""
  for dir in cmd/*/; do
    [ -d "$dir" ] || continue
    [ -z "$app_name" ] || die "cmd/ holds more than one binary; set app_name in $provenance"
    app_name="$(basename "$dir")"
  done
  [ -n "$app_name" ] || die "cannot find a binary under cmd/; set app_name in $provenance"
fi

[ -n "$template" ] || die "no template reference in $provenance; pass --template"

is_rev() {
  printf '%s' "$1" | grep -Eq '^[0-9a-f]{40}$'
}

[ -n "$from" ] ||
  die "$provenance records no base revision. Pass the revision of the template
       this project was stamped from: --from <40-char commit>"
is_rev "$from" || die "--from '$from' is not a 40-character commit"

if [ -z "$to" ]; then
  to="$(nix flake metadata --json --refresh "$template" | jq -r '.locked.rev // empty')" ||
    die "could not read $template"
  [ -n "$to" ] ||
    die "$template resolved to no revision (a dirty local checkout does not have one); pass --to"
fi
is_rev "$to" || die "--to '$to' is not a 40-character commit"

if [ "$from" = "$to" ]; then
  printf 'rebase: already on template %s — nothing to do\n' "${to:0:7}"
  exit 0
fi

tmp="$(mktemp -d "${TMPDIR:-/tmp}/rebase.XXXXXX")"
keep=0
cleanup() {
  [ "$keep" -eq 1 ] || rm -rf "$tmp"
}
trap cleanup EXIT

# `templates.<attr>.path` evaluates to the template directory inside the
# flake's source, so one `nix eval` per side materialises both trees. A
# template-only flake has no inputs, which is why this costs a fetch and not a
# nixpkgs evaluation.
materialise() {
  local rev="$1" dest="$2" src
  case "$template" in
    *\?*) src="$template&rev=$rev" ;;
    *) src="$template?rev=$rev" ;;
  esac
  src="$(nix eval --raw "$src#templates.$attr.path")" ||
    die "cannot evaluate $template at $rev — is that revision in the template repo?"
  cp -r "$src" "$dest"
  chmod -R u+w "$dest"
}

# Everything `nix run .#bootstrap` did to the tree, so that what is left is
# the upstream change and nothing else. Kept deliberately small: the rules
# have to stay stable across revisions, because this copy of the script
# renders *both* sides. A new placeholder in a later template revision is
# therefore only handled from the rebase after the one that lands it.
render() {
  local dest="$1" file
  while IFS= read -r file; do
    # This file is the one that must keep the placeholders literal, since it
    # is the code doing the substituting — rewriting them inside it breaks
    # the next rebase. bootstrap.sh skips it for the same reason.
    if [ "$file" = "$dest/scripts/rebase.sh" ]; then
      continue
    fi
    if grep -q -e MODULE_PATH -e APPNAME "$file"; then
      sed -i -e "s|MODULE_PATH|$module_path|g" -e "s|APPNAME|$app_name|g" "$file"
    fi
  done < <(find "$dest" -type f -print)

  [ ! -d "$dest/cmd/APPNAME" ] || mv "$dest/cmd/APPNAME" "$dest/cmd/$app_name"

  rm -f "$dest/scripts/bootstrap.sh"
  sed -i '/# BOOTSTRAP-START/,/# BOOTSTRAP-END/d' "$dest/flake.nix"
  # Bootstrap re-formats after cutting that block, and the stray blank line it
  # leaves behind would otherwise read as a local edit in every rebase.
  nixfmt "$dest/flake.nix"
}

materialise "$from" "$tmp/base"
materialise "$to" "$tmp/next"
render "$tmp/base"
render "$tmp/next"

# Never merged, for the same reason `vendor/` is never hand-edited: these are
# generated, and conflict markers in them are worse than useless. Taken
# wholesale when untouched locally, reported otherwise.
no_merge() {
  case "$1" in
    flake.lock | go.sum | vendor/*) return 0 ;;
    *) return 1 ;;
  esac
}

files() {
  (cd "$1" && find . -type f -print | sed 's|^\./||' | LC_ALL=C sort)
}

links() {
  (cd "$1" && find . -type l -print | sed 's|^\./||' | LC_ALL=C sort)
}

is_text() {
  local f
  for f in "$@"; do
    [ -s "$f" ] || continue
    grep -Iqs '' "$f" || return 1
  done
}

mkdir -p "$tmp/out"
: >"$tmp/copy"
: >"$tmp/delete"
: >"$tmp/report"

record() {
  printf '%s\t%s\t%s\n' "$1" "$2" "${3-}" >>"$tmp/report"
}

# Queue the merged or upstream content for the apply phase instead of writing
# it now: a walk that writes as it goes leaves a half-rebased tree behind if it
# fails in the middle, and --dry-run would need a second code path.
stage() {
  local rel="$1" src="$2"
  mkdir -p "$tmp/out/$(dirname "$rel")"
  cp "$src" "$tmp/out/$rel"
  printf '%s\n' "$rel" >>"$tmp/copy"
}

conflicts=0

while IFS= read -r rel; do
  [ "$rel" != "$provenance" ] || continue # this script owns it

  base="$tmp/base/$rel"
  next="$tmp/next/$rel"

  # Unchanged upstream: no opinion, whatever the project did with it.
  if [ -f "$base" ] && [ -f "$next" ] && cmp -s "$base" "$next"; then
    continue
  fi

  if [ ! -f "$next" ]; then
    # Dropped upstream. Only remove it when the project never touched it —
    # deleting someone's modified file is not a merge, it is data loss.
    if [ ! -e "$rel" ]; then
      continue
    elif cmp -s "$base" "$rel"; then
      printf '%s\n' "$rel" >>"$tmp/delete"
      record removed "$rel"
    else
      record skipped "$rel" "dropped upstream, modified here — delete it yourself if you agree"
    fi
    continue
  fi

  if [ ! -f "$base" ]; then
    # New upstream file.
    if [ ! -e "$rel" ]; then
      stage "$rel" "$next"
      record added "$rel"
    elif ! cmp -s "$next" "$rel"; then
      record skipped "$rel" "added upstream, and you already have a different one"
    fi
    continue
  fi

  # Changed upstream.
  if [ ! -e "$rel" ]; then
    record skipped "$rel" "changed upstream, absent here — deleted on purpose?"
  elif cmp -s "$rel" "$next"; then
    : # already identical to the new template
  elif cmp -s "$rel" "$base"; then
    stage "$rel" "$next"
    record updated "$rel"
  elif no_merge "$rel"; then
    record skipped "$rel" "generated and locally changed — regenerate it instead"
  elif ! is_text "$base" "$next" "$rel"; then
    record skipped "$rel" "binary, and changed on both sides"
  else
    mkdir -p "$tmp/out/$(dirname "$rel")"
    cp "$rel" "$tmp/out/$rel"
    hits=0
    git merge-file \
      -L "$rel" \
      -L "template ${from:0:7}" \
      -L "template ${to:0:7}" \
      "$tmp/out/$rel" "$base" "$next" || hits=$?
    [ "$hits" -le 127 ] || die "git merge-file failed on $rel"
    printf '%s\n' "$rel" >>"$tmp/copy"
    if [ "$hits" -eq 0 ]; then
      record merged "$rel"
    else
      conflicts=$((conflicts + hits))
      record CONFLICT "$rel" "$hits unresolved"
    fi
  fi
done < <(cat <(files "$tmp/base") <(files "$tmp/next") | LC_ALL=C sort -u)

# Symlinks (AGENTS.md -> CLAUDE.md) are listed separately by find and cannot be
# merged. Only ever created, never retargeted over the top of a local one.
while IFS= read -r rel; do
  [ -n "$rel" ] || continue
  if [ ! -e "$rel" ] && [ ! -L "$rel" ]; then
    mkdir -p "$tmp/out/$(dirname "$rel")"
    cp -a "$tmp/next/$rel" "$tmp/out/$rel"
    printf '%s\n' "$rel" >>"$tmp/copy"
    record added "$rel"
  fi
done < <(links "$tmp/next")

printf 'rebase: %s#%s  %s -> %s\n\n' "$template" "$attr" "${from:0:7}" "${to:0:7}"

if [ -s "$tmp/report" ]; then
  LC_ALL=C sort -k2 "$tmp/report" |
    awk -F'\t' '{ printf "  %-9s %s%s\n", $1, $2, ($3 == "" ? "" : "  — " $3) }'
  printf '\n'
else
  printf '  no file in this project is affected by the change\n\n'
fi

if [ "$dry_run" -eq 1 ]; then
  keep=1
  printf 'Dry run — nothing written. The two rendered templates are kept for\n'
  printf 'inspection; diff them to see the whole upstream change:\n\n'
  printf '  git diff --no-index %s %s\n' "$tmp/base" "$tmp/next"
  exit 0
fi

while IFS= read -r rel; do
  [ -n "$rel" ] || continue
  mkdir -p "$(dirname "$rel")"
  cp -a "$tmp/out/$rel" "$rel"
done <"$tmp/copy"

while IFS= read -r rel; do
  [ -n "$rel" ] || continue
  rm -f "$rel"
done <"$tmp/delete"

# The base has moved whether or not the markers are resolved yet, exactly as it
# would after a conflicted `git merge`. Recording the new revision is part of
# the same working-tree change, so `git restore .` still undoes all of it.
jq -n \
  --arg template "$template" \
  --arg attr "$attr" \
  --arg rev "$to" \
  --arg app_name "$app_name" \
  --arg module_path "$module_path" \
  --arg updated "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  '{ $template, $attr, $rev, $app_name, $module_path, $updated }' >"$provenance"

# `nix flake check` builds from the git tree, so a file git has never seen is
# absent from the build rather than stale — the same trap `make deps` avoids by
# staging what it writes. Intent-to-add is enough; Nix reads content from the
# working tree.
git add -N -- "$provenance" >/dev/null 2>&1 || true
while IFS= read -r rel; do
  [ -n "$rel" ] || continue
  git add -N -- "$rel" >/dev/null 2>&1 || true
done <"$tmp/copy"

printf "Applied as unstaged working-tree changes: 'git diff' is the review, and\n"
printf "'git restore .' abandons it (newly added files are listed above).\n\n"

if [ "$conflicts" -gt 0 ]; then
  keep=1
  printf 'Next — %d conflict(s) to resolve first:\n\n' "$conflicts"
  printf "  grep -rln '^<<<<<<< ' --exclude-dir=.git .\n"
  printf '  git diff --no-index %s %s   # what upstream actually changed\n' "$tmp/base" "$tmp/next"
else
  printf 'Next:\n\n'
fi

printf '  make deps     # only if go.mod changed\n'
printf '  make update   # if flake.lock was skipped, or flake.nix gained packages\n'
printf '  direnv reload # or re-enter nix develop, so new dev-shell tools are on PATH\n'
printf '  make check\n'
printf '  git add -A && git commit -m "rebase onto template %s"\n' "${to:0:7}"

# Match `git merge`: a merge with conflicts in it did not succeed, and a hook
# or a script driving this needs to be able to tell.
[ "$conflicts" -eq 0 ] || exit 1
