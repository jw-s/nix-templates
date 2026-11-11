#!/bin/sh
# Non-zero, but neither an assertion failure nor a build failure: a broken
# invocation. redgreen must not count this as a red — an exit code it cannot
# classify is not a verdict.
echo "go: no such tool \"frobnicate\"" >&2
exit 1
