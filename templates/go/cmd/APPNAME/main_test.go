package main

import (
	"errors"
	"flag"
	"io"
	"strings"
	"testing"

	"MODULE_PATH/internal/version"
)

func TestRunPrintsVersion(t *testing.T) {
	var stdout strings.Builder

	if err := run([]string{"-version"}, &stdout, io.Discard); err != nil {
		t.Fatalf("run() = %v, want nil", err)
	}

	if got, want := strings.TrimSpace(stdout.String()), version.Version; got != want {
		t.Errorf("stdout = %q, want %q", got, want)
	}
}

func TestRunRejectsUnknownFlag(t *testing.T) {
	var stdout, stderr strings.Builder

	err := run([]string{"-nope"}, &stdout, &stderr)
	if err == nil {
		t.Fatal("run() = nil, want an error for an unknown flag")
	}
	if errors.Is(err, flag.ErrHelp) {
		t.Errorf("run() = %v, want a parse error rather than ErrHelp", err)
	}
	if stdout.Len() != 0 {
		t.Errorf("stdout = %q, want nothing written on a parse failure", stdout.String())
	}

	// Asserting that the diagnostic reaches the *injected* stderr, not just
	// that an error came back. Without this, deleting fs.SetOutput(stderr)
	// leaves every test green while usage output escapes to the real
	// os.Stderr — a mutant `make mutate` catches and nothing else does.
	if !strings.Contains(stderr.String(), "-nope") {
		t.Errorf("stderr = %q, want the flag package's diagnostic naming -nope", stderr.String())
	}
}
