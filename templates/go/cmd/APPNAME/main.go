// Command APPNAME is the entry point. Keep it thin: flag parsing, wiring, and
// exit codes only. Logic belongs in internal/ where it can be tested without a
// process boundary.
package main

import (
	"errors"
	"flag"
	"fmt"
	"io"
	"os"

	"MODULE_PATH/internal/version"
)

func main() {
	if err := run(os.Args[1:], os.Stdout, os.Stderr); err != nil {
		if errors.Is(err, flag.ErrHelp) {
			return
		}
		fmt.Fprintf(os.Stderr, "APPNAME: %v\n", err)
		os.Exit(1)
	}
}

// run holds everything main does, minus the exit. No os.Exit and no globals, so
// a test can call it directly and assert on output.
func run(args []string, stdout, stderr io.Writer) error {
	fs := flag.NewFlagSet("APPNAME", flag.ContinueOnError)
	fs.SetOutput(stderr)
	showVersion := fs.Bool("version", false, "print the version and exit")

	if err := fs.Parse(args); err != nil {
		return err
	}

	if *showVersion {
		_, err := fmt.Fprintln(stdout, version.Version)
		return err
	}

	_, err := fmt.Fprintf(stdout, "hello from APPNAME (%s)\n", version.Version)
	return err
}
