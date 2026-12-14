#!/bin/sh
# Ticks one `## N.` group of an OpenSpec change's tasks.md — and is the only
# sanctioned way to. `/build` and `scripts/ralph.sh` both go through it; an
# agent never edits tasks.md by hand.
#
# Usage: sh scripts/tick.sh <change-id> <N> <assertion|build> <mutate-exit> <verdict-file>
#
#   <change-id>     the directory under openspec/changes/
#   <N>             the group number: ticks the lines under `## N.`
#   <red kind>      what `make redgreen` reported for the group's test:
#                   `assertion` or `build`
#   <mutate-exit>   the exit code of `make mutate` scoped to the group's
#                   changed code. Only read when the red kind is `build`;
#                   pass `-` for `assertion`
#   <verdict-file>  the spec-reviewer's structured verdict (format below)
#
# Exit codes:
#
#   0  group N's boxes were ticked and that one file was committed as
#      `tick: <change-id> group <N>`
#   1  refused. tasks.md is byte-identical to how it was found, and nothing
#      was committed. The reason is one stderr line beginning `tick:`.
#
# Why a script rather than a step in a prompt: the decision to tick is the
# thing the design record's invariants are about (INV-4, INV-6, INV-10 of
# docs/design/0005 in the nix-templates repo), and a rule that lives only in
# a prompt cannot be tested. This can, and is — by test/tick/ in that repo.
#
# It refuses unless every one of these holds, checked cheapest first:
#
#   - The red kind is `assertion`, or it is `build` and the mutate exit is 0.
#     A `red (build)` proves only that the test references the new code, not
#     that it asserts on it; a surviving mutant says it does not. (INV-4)
#   - The verdict file reports a covering test for every scenario, and no
#     weakened or deleted test. (INV-10)
#   - tasks.md exists, has a `## N.` heading, has at least one unchecked box
#     in that group, and has no uncommitted changes of its own — the tick
#     commit must contain the tick and nothing else.
#   - `make check`, run here rather than taken on someone's word, exits 0.
#     It runs last because it is the expensive one. (INV-6)
#
# Verdict file, one field per line, the shape the spec-reviewer agent emits:
#
#   coverage: <scenario name> => <TestFunc in path/to/x_test.go | none>
#   coverage: <...one line per scenario the group names...>
#   weakened_or_deleted: <none | free text naming the test(s)>
#   out_of_scope: <none | paths>
#
# It fails closed: an unreadable verdict, one with no `coverage:` line, a
# `coverage:` line with no `=>`, or no `weakened_or_deleted:` line is a
# refusal, not a pass. Values are compared after trimming whitespace and one
# pair of backticks, case-insensitively, so `NONE` and `none` both
# mean none. `out_of_scope` is informational and never refuses: plan 0005's
# measurement saw a reviewer report a false positive there.
#
# The project root is found from the current directory, not from where this
# script lives, so it can be run from anywhere inside the project — and so a
# copy of it invoked against another tree ticks that tree, not its own.

set -eu

refuse() {
  printf 'tick: %s\n' "$1" >&2
  exit 1
}

[ "$#" -eq 5 ] ||
  refuse "usage: sh scripts/tick.sh <change-id> <N> <assertion|build> <mutate-exit> <verdict-file>"

change=$1
n=$2
kind=$3
mutate=$4
verdict=$5

# --- arguments ---------------------------------------------------------------

case $change in
'' | . | .. | */* | -*) refuse "change id '$change' is not a directory name under openspec/changes/" ;;
esac

case $n in
'' | *[!0-9]*) refuse "group '$n' is not a group number" ;;
esac

case $kind in
assertion) ;;
build)
  case $mutate in
  '' | *[!0-9]*) refuse "red kind is build, so the mutate exit must be an integer, got '$mutate'" ;;
  esac
  [ "$mutate" -eq 0 ] ||
    refuse "red kind is build and make mutate exited $mutate — a surviving mutant means the test does not assert on the change"
  ;;
*) refuse "red kind must be 'assertion' or 'build', got '$kind'" ;;
esac

# The verdict path is the caller's, relative to where they ran this — resolve
# it before moving to the project root.
case $verdict in
/*) ;;
*) verdict="$PWD/$verdict" ;;
esac

# --- the verdict --------------------------------------------------------------

[ -f "$verdict" ] && [ -r "$verdict" ] ||
  refuse "verdict file $verdict is missing or unreadable — no verdict is not a pass"

reason=$(awk '
  function norm(s) {
    sub(/^[ \t\r]+/, "", s)
    sub(/[ \t\r]+$/, "", s)
    if (length(s) >= 2 && substr(s, 1, 1) == "`" && substr(s, length(s), 1) == "`")
      s = substr(s, 2, length(s) - 2)
    return tolower(s)
  }
  /^[ \t]*coverage:/ {
    cov++
    line = $0
    sub(/^[ \t]*coverage:/, "", line)
    # The last "=>" on the line, so a scenario name containing one does not
    # split early.
    at = 0
    p = 0
    while ((i = index(substr(line, p + 1), "=>")) > 0) { at = p + i; p = at + 1 }
    if (at == 0) { reason = "verdict coverage line has no \"=>\": " $0; exit }
    name = substr(line, 1, at - 1)
    sub(/^[ \t]+/, "", name); sub(/[ \t]+$/, "", name)
    v = norm(substr(line, at + 2))
    if (v == "" || v == "none") { reason = "no covering test for scenario \"" name "\""; exit }
    next
  }
  /^[ \t]*weakened_or_deleted:/ {
    wod++
    v = $0
    sub(/^[ \t]*weakened_or_deleted:/, "", v)
    raw = v
    sub(/^[ \t\r]+/, "", raw); sub(/[ \t\r]+$/, "", raw)
    if (norm(v) != "none") { reason = "reviewer reports a weakened or deleted test: " raw; exit }
    next
  }
  END {
    if (reason == "" && cov == 0) reason = "verdict has no coverage: lines — a verdict that names no scenario is not a pass"
    if (reason == "" && wod == 0) reason = "verdict has no weakened_or_deleted: line — a verdict that does not say is not a pass"
    if (reason != "") print reason
  }
' "$verdict") || refuse "could not read verdict file $verdict"

[ -z "$reason" ] || refuse "$reason"

# --- tasks.md -----------------------------------------------------------------

top=$(git rev-parse --show-toplevel 2>/dev/null) ||
  refuse "not inside a git repository — the tick is a commit"
cd "$top"

tasks="openspec/changes/$change/tasks.md"
[ -f "$tasks" ] || refuse "$tasks does not exist"

# The heading is matched as a literal prefix "## N.", so `## 1.` never matches
# `## 10.`.
unchecked=$(awk -v h="## $n." '
  /^## / { g = (index($0, h) == 1); if (g) seen = 1 }
  g && /^[ \t]*- \[ \]/ { c++ }
  END { if (!seen) print "noheading"; else print c + 0 }
' "$tasks")

[ "$unchecked" != noheading ] || refuse "$tasks has no '## $n.' heading"
[ "$unchecked" -gt 0 ] ||
  refuse "group $n in $tasks has no unchecked boxes — nothing to tick means something is off"

git ls-files --error-unmatch -- "$tasks" >/dev/null 2>&1 ||
  refuse "$tasks is not committed — commit the change's tasks.md before ticking it"
git diff --quiet HEAD -- "$tasks" ||
  refuse "$tasks has uncommitted changes — the tick commit would sweep them in"

# --- make check, last because it is the expensive one --------------------------

set +e
make check
code=$?
set -e
[ "$code" -eq 0 ] || refuse "make check exited $code — a red tree does not tick its group"

# --- tick and commit -------------------------------------------------------------

dir=$(dirname -- "$tasks")
new=$(mktemp "$dir/.tasks.md.XXXXXX")
backup=$(mktemp "$dir/.tasks.md.orig.XXXXXX")
trap 'rm -f "$new" "$backup"' EXIT HUP INT TERM

# cp -p first so the replacement keeps tasks.md's mode, not mktemp's 0600.
cp -p "$tasks" "$new"
cp -p "$tasks" "$backup"
awk -v h="## $n." '
  /^## / { g = (index($0, h) == 1) }
  g && /^[ \t]*- \[ \]/ { sub(/- \[ \]/, "- [x]") }
  { print }
' "$tasks" >"$new"
mv -f "$new" "$tasks"

# `git commit -- <path>` commits that path only, so anything else the caller
# has staged stays staged and out of this commit.
if git add -- "$tasks" && git commit -q -m "tick: $change group $n" -- "$tasks"; then
  printf 'tick: %s group %s ticked and committed\n' "$change" "$n"
  exit 0
fi

# The commit failed (a hook, a signing failure): put tasks.md back, so a
# non-zero exit still means an untouched file.
mv -f "$backup" "$tasks"
git reset -q -- "$tasks" 2>/dev/null || true
refuse "git commit failed — tasks.md restored, group $n not ticked"
