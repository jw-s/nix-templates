#!/bin/sh
# Delivers SIGINT to redgreen.sh itself, mid-run, while the non-test half of
# the diff is reverse-applied — which is the only moment at which failing to
# restore would eat the user's uncommitted work: the restoring trap exists for
# exactly this instant.
#
# POSIX sh runs a trap once the current foreground command completes, so what
# the fixture observes is "restored after this stub returns", not "restored
# mid-syscall". That is the same guarantee a user's Ctrl-C gets.
kill -INT "$PPID"
exit 1
