package version

import "testing"

func TestVersionIsNeverEmpty(t *testing.T) {
	// A bad -ldflags path silently stamps an empty string rather than failing
	// the build, so assert the invariant instead of the value.
	if Version == "" {
		t.Fatal("Version is empty; expected a stamped version or the \"dev\" default")
	}
}
