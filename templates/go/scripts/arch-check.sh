#!/bin/sh
# Checks docs/design/ARCHITECTURE.md against the tree it claims to describe.
#
# An architecture overview rots because nothing contradicts it. This is what
# contradicts it. Three questions, all mechanically answerable:
#
#   1. Does the doc name a package that no longer exists?
#   2. Does the tree have a top-level internal/ package the doc never mentions?
#   3. Does the doc link a design record that is not there?
#
# Deliberately shallow: only top-level internal/* packages are required to
# appear, because forcing every leaf into the prose is how the doc becomes a
# worse `go list` and stops being read. Nested packages may be mentioned and
# are still checked for existence if they are.
#
# No ARCHITECTURE.md means no opinion — exit 0. The overview is opt-in, and a
# project that does not want one should not have a failing gate.

set -eu

doc="docs/design/ARCHITECTURE.md"

if [ ! -f "$doc" ]; then
  exit 0
fi

fail=0

note() {
  printf '%s\n' "$1" >&2
  fail=1
}

# 1. Packages the doc names that are gone. Matches internal/<name> and deeper.
#    Trailing punctuation and backticks are stripped by the character class.
for path in $(grep -o 'internal/[A-Za-z0-9_][A-Za-z0-9_/-]*' "$doc" | sort -u); do
  if [ ! -d "$path" ]; then
    note "$doc describes '$path', which does not exist"
  fi
done

# 2. Top-level internal/ packages the doc has never heard of.
if [ -d internal ]; then
  for dir in internal/*/; do
    [ -d "$dir" ] || continue
    path="${dir%/}"
    if ! grep -q "$path" "$doc"; then
      note "'$path' exists but $doc does not mention it"
    fi
  done
fi

# 3. Design records the doc links that are not there. Catches a renumbered or
#    deleted record leaving a dangling citation.
for record in $(grep -o '[0-9][0-9][0-9][0-9]-[a-z0-9-]*\.md' "$doc" | sort -u); do
  if [ ! -f "docs/design/$record" ]; then
    note "$doc links docs/design/$record, which does not exist"
  fi
done

if [ "$fail" -ne 0 ]; then
  cat >&2 <<'EOF'

The overview no longer matches the tree. Fix whichever is wrong — usually the
doc, occasionally the package layout. If a package is deliberately too minor to
appear, say so in one line under "Deliberately not described" rather than
deleting this check.
EOF
  exit 1
fi
