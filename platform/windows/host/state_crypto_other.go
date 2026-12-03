//go:build !windows

package main

import "errors"

func protectStateBytes(_ []byte) ([]byte, error) {
	return nil, nil
}

func unprotectStateBytes(_ []byte) ([]byte, error) {
	return nil, errors.New("DPAPI state is only readable on Windows")
}
