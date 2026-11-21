#!/bin/sh
# Checks docs/design/ARCHITECTURE.md against the tree it claims to describe.
#
# This is the root-level sibling of templates/go/scripts/arch-check.sh. That
# one ships into every stamped project and checks internal/*; this one stays
# here and checks templates/*, because this repo's "packages" are templates,
# not Go internals. The two scripts look alike on purpose — they ask the same
# three questions of two different trees — but neither should import the
# other: one is copied verbatim into projects that will never see this file,
# the other never leaves this repo.
#
#   1. Does the doc name a template directory that no longer exists?
#   2. Does the tree have a top-level templates/* directory the doc never
#      mentions?
#   3. Does the doc link a design record that is not there?
#
# No ARCHITECTURE.md means no opinion — exit 0. The overview is opt-in, and a
# repo that does not want one should not have a failing gate.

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

# 1. Template directories the doc names that are gone. Matches templates/<name>
#    only, not anything deeper: a deeper mention is usually a specific file in
#    running prose (e.g. "templates/go/scripts/redgreen.sh"), and the Go
#    version's character class, applied to a path with a file extension,
#    stops at the dot and checks a truncated path that was never going to
#    exist. Top-level is also all rule 2 below ever requires the doc to say.
for path in $(grep -o 'templates/[A-Za-z0-9_-]\+' "$doc" | sort -u); do
  if [ ! -e "$path" ]; then
    note "$doc describes '$path', which does not exist"
  fi
done

# 2. Top-level templates/* directories the doc has never heard of.
if [ -d templates ]; then
  for dir in templates/*/; do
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

The overview no longer matches the tree. Fix whichever is wrong -- usually the
doc, occasionally the template layout. If a template is deliberately too minor
to describe, say so under "Deliberately not described" rather than weakening
this check.
EOF
  exit 1
fi
