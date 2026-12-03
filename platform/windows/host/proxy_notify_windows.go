//go:build windows

package main

import "syscall"

const (
	internetOptionRefresh         = 37
	internetOptionSettingsChanged = 39
)

var (
	wininetDLL            = syscall.NewLazyDLL("wininet.dll")
	procInternetSetOption = wininetDLL.NewProc("InternetSetOptionW")
)

// notifySystemProxyChanged asks WinINET (and therefore Edge/Chrome and other
// system-proxy consumers) to reload proxy settings from the registry. Without
// this call an already running browser can keep using the old proxy settings.
func notifySystemProxyChanged() {
	if err := wininetDLL.Load(); err != nil {
		return
	}
	_, _, _ = procInternetSetOption.Call(0, internetOptionSettingsChanged, 0, 0)
	_, _, _ = procInternetSetOption.Call(0, internetOptionRefresh, 0, 0)
}
