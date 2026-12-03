//go:build !windows

package main

func isRunningAsAdministrator() bool {
	return true
}
