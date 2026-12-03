//go:build windows

package main

import (
	"os/exec"
	"strings"
)

func isRunningAsAdministrator() bool {
	groups := exec.Command("whoami", "/groups", "/fo", "csv", "/nh")
	configureHiddenProcess(groups)
	if output, err := groups.Output(); err == nil {
		text := string(output)
		if strings.Contains(text, "S-1-16-12288") ||
			strings.Contains(text, "S-1-16-16384") {
			return true
		}
	}
	session := exec.Command("net", "session")
	configureHiddenProcess(session)
	return session.Run() == nil
}
