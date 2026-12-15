#!/bin/sh
# The unattended loop over an OpenSpec change: one `## N.` group per fresh
# `claude -p` call, until every group is ticked or something says stop.
#
# Usage: sh scripts/ralph.sh <change-id>
#
# Each iteration finds the first unchecked group of
# openspec/changes/<change-id>/tasks.md — the first `## N.` heading whose
# section (up to the next `## ` heading, or EOF) holds a `- [ ]` line,
# indented sub-items included — and runs
#
#   claude -p "/build <change-id> --group <N>" $RALPH_CLAUDE_FLAGS
#
# whose contract is: exit 0 means group N was ticked and committed (by
# scripts/tick.sh, the only thing that ever ticks a box); non-zero means
# tasks.md is untouched. A fresh process per group is the point — one thing
# per loop, a clean context each pass, state carried only in files and git.
#
# Exit codes, distinct so a caller can tell the stops apart:
#
#   0  no unchecked group remains
#   1  stopped on a failed unit: `claude` exited non-zero, or exited 0 while
#      the group it was given still has an unchecked box
#   2  refused before running anything: bad arguments, a bad
#      RALPH_MAX_ITERATIONS, no tasks.md, no `claude` on PATH
#   3  stopped at the iteration cap with unchecked groups left
#
# One `ralph:` line per iteration goes to stderr — the group and what
# happened to it — plus one line saying why the loop stopped.
#
# Environment:
#
#   RALPH_MAX_ITERATIONS  the cap; a positive integer, default 20 (below)
#   RALPH_CLAUDE_FLAGS    extra flags appended to every `claude -p` call, word
#                         split, e.g. a permission mode. Default empty: how
#                         much an unattended agent may do is the caller's
#                         decision, not this script's.
#
# What it does not do: run `make check` itself. "Stop when `make check` is
# red" is enforced one level down — tick.sh runs `make check` before it ticks
# and refuses on red, so a red unit comes back here as a non-zero `claude`
# exit and stops the loop. Running the gate again here would double a
# minutes-long Nix build per group to learn nothing tick.sh has not already
# refused on.
#
# The project root is found from the current directory, not from where this
# script lives, so it can be run from anywhere inside the project — and so a
# copy of it invoked against another tree drives that tree, not its own.
# (test/ralph/ in the nix-templates repo depends on exactly that.)

set -eu

# The cap. Bigger than any change ought to be — a change with more than 20
# groups is several changes — and small enough that a unit stuck in some
# loop this script cannot see stops burning calls within a working day,
# rather than running until someone notices. A wrong cap fails safe: it
# stops early, with exit 3, and running this again picks up where it left
# off.
default_max=20

say() {
  printf 'ralph: %s\n' "$1" >&2
}

refuse() {
  say "$1"
  exit 2
}

[ "$#" -eq 1 ] || refuse "usage: sh scripts/ralph.sh <change-id>"
change=$1

case $change in
'' | . | .. | */* | -*) refuse "change id '$change' is not a directory name under openspec/changes/" ;;
esac

# Set-but-empty is refused, not read as "use the default": a fixture or a
# caller that meant to set a cap and produced nothing should hear about it.
max=${RALPH_MAX_ITERATIONS-$default_max}
case $max in
'' | *[!0-9]*) refuse "RALPH_MAX_ITERATIONS must be a positive integer, got '$max'" ;;
esac
[ "$max" -gt 0 ] 2>/dev/null ||
  refuse "RALPH_MAX_ITERATIONS must be a positive integer, got '$max'"

flags=${RALPH_CLAUDE_FLAGS-}

top=$(git rev-parse --show-toplevel 2>/dev/null) ||
  refuse "not inside a git repository"
cd "$top"

tasks="openspec/changes/$change/tasks.md"
[ -f "$tasks" ] || refuse "$tasks does not exist"

command -v claude >/dev/null 2>&1 || refuse "no 'claude' on PATH"

# first_unchecked: the number of the first `## N.` group with a `- [ ]` line,
# or nothing. A `## ` heading that is not numbered ends the group before it
# and starts none, so boxes under it are never a unit.
first_unchecked() {
  awk '
    /^## / {
      g = ""
      if (match($0, /^## [0-9]+\./)) g = substr($0, 4, RLENGTH - 4)
      next
    }
    g != "" && /^[ \t]*- \[ \]/ { print g; exit }
  ' "$tasks"
}

# unchecked_in <N>: how many `- [ ]` lines group N still has, or `noheading`.
# The heading is matched as the literal prefix "## N.", the same way tick.sh
# matches it, so the two can never disagree about which lines are group N.
unchecked_in() {
  awk -v h="## $1." '
    /^## / { g = (index($0, h) == 1); if (g) seen = 1 }
    g && /^[ \t]*- \[ \]/ { c++ }
    END { if (!seen) print "noheading"; else print c + 0 }
  ' "$tasks"
}

i=0
while :; do
  n=$(first_unchecked)
  if [ -z "$n" ]; then
    say "every group in $tasks is ticked, after $i iteration(s)"
    exit 0
  fi
  if [ "$i" -ge "$max" ]; then
    say "stopped at the iteration cap ($max) with group $n still unticked"
    exit 3
  fi
  i=$((i + 1))

  # The one command allowed to fail: its exit code is the unit's verdict, so
  # it is inspected rather than left to kill the script. stdin is closed so
  # nothing the caller happened to pipe in becomes part of the prompt, and
  # globbing is off so a flag like `--allowedTools 'Bash(*)'` reaches claude
  # as written.
  set +e
  set -f
  # shellcheck disable=SC2086 # RALPH_CLAUDE_FLAGS is word-split on purpose
  claude -p "/build $change --group $n" $flags </dev/null
  code=$?
  set +f
  set -e

  if [ "$code" -ne 0 ]; then
    say "iteration $i: group $n: claude exited $code, group left unticked; stopping"
    exit 1
  fi

  [ -f "$tasks" ] || {
    say "iteration $i: group $n: claude exited 0 but $tasks is gone; stopping"
    exit 1
  }
  left=$(unchecked_in "$n")
  if [ "$left" = noheading ]; then
    say "iteration $i: group $n: claude exited 0 but $tasks no longer has a '## $n.' heading; stopping"
    exit 1
  fi
  # Exit 0 is supposed to mean "ticked". A 0 that ticked nothing is a broken
  # contract, and looping on it would just burn the cap on the same group.
  if [ "$left" -gt 0 ]; then
    say "iteration $i: group $n: claude exited 0 but the group still has $left unchecked box(es); stopping"
    exit 1
  fi
  say "iteration $i: group $n: ticked"
done
