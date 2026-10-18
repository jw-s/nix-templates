// Package version reports the build version.
package version

// Version is stamped at link time by the Nix build via
// -ldflags "-X MODULE_PATH/internal/version.Version=<version>".
// Plain `go build` and `go run` leave it at "dev", which is the signal that a
// binary did not come from `nix build`.
var Version = "dev"
