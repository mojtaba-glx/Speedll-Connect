//go:build windows

package main

import (
	"errors"
	"syscall"
	"unsafe"
)

type dataBlob struct {
	cbData uint32
	pbData *byte
}

var (
	crypt32DLL           = syscall.NewLazyDLL("crypt32.dll")
	kernel32DLL          = syscall.NewLazyDLL("kernel32.dll")
	procCryptProtectData = crypt32DLL.NewProc("CryptProtectData")
	procCryptUnprotect   = crypt32DLL.NewProc("CryptUnprotectData")
	procLocalFree        = kernel32DLL.NewProc("LocalFree")
)

const cryptProtectUIForbidden = 0x1

func protectStateBytes(plain []byte) ([]byte, error) {
	if len(plain) == 0 {
		return nil, nil
	}
	input := dataBlob{
		cbData: uint32(len(plain)),
		pbData: &plain[0],
	}
	var output dataBlob
	result, _, callErr := procCryptProtectData.Call(
		uintptr(unsafe.Pointer(&input)),
		0,
		0,
		0,
		0,
		cryptProtectUIForbidden,
		uintptr(unsafe.Pointer(&output)),
	)
	if result == 0 {
		if callErr != nil && callErr != syscall.Errno(0) {
			return nil, callErr
		}
		return nil, errors.New("DPAPI encryption failed")
	}
	defer procLocalFree.Call(uintptr(unsafe.Pointer(output.pbData)))
	protected := unsafe.Slice(output.pbData, output.cbData)
	return append([]byte(nil), protected...), nil
}

func unprotectStateBytes(protected []byte) ([]byte, error) {
	if len(protected) == 0 {
		return nil, errors.New("empty DPAPI payload")
	}
	input := dataBlob{
		cbData: uint32(len(protected)),
		pbData: &protected[0],
	}
	var output dataBlob
	result, _, callErr := procCryptUnprotect.Call(
		uintptr(unsafe.Pointer(&input)),
		0,
		0,
		0,
		0,
		cryptProtectUIForbidden,
		uintptr(unsafe.Pointer(&output)),
	)
	if result == 0 {
		if callErr != nil && callErr != syscall.Errno(0) {
			return nil, callErr
		}
		return nil, errors.New("DPAPI decryption failed")
	}
	defer procLocalFree.Call(uintptr(unsafe.Pointer(output.pbData)))
	plain := unsafe.Slice(output.pbData, output.cbData)
	return append([]byte(nil), plain...), nil
}
