package main

import (
	"context"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/url"
	"strings"
	"time"
)

const defaultVerifyURL = "http://www.gstatic.com/generate_204"

var verifyTunnelFunc = verifyTunnelViaProxy

// verifyTunnelViaProxy performs an HTTP request through the local mixed
// inbound. It only reports success when the request reaches the target and
// returns 200/204, preventing the UI from declaring a dead tunnel connected
// merely because the local port opened.
func verifyTunnelViaProxy(proxyAddress, targetURL string) error {
	target := strings.TrimSpace(targetURL)
	if target == "" {
		target = defaultVerifyURL
	}
	parsedTarget, err := url.Parse(target)
	if err != nil || parsedTarget.Host == "" {
		return fmt.Errorf("آدرس تست اتصال نامعتبر است (ERR-TUNNEL-VERIFY)")
	}
	if parsedTarget.Scheme != "http" && parsedTarget.Scheme != "https" {
		return fmt.Errorf("طرح آدرس تست اتصال باید http یا https باشد (ERR-TUNNEL-VERIFY)")
	}

	proxyURL := &url.URL{Scheme: "http", Host: proxyAddress}
	transport := &http.Transport{
		Proxy:                 http.ProxyURL(proxyURL),
		DialContext:           (&net.Dialer{Timeout: 6 * time.Second}).DialContext,
		TLSHandshakeTimeout:   6 * time.Second,
		ResponseHeaderTimeout: 7 * time.Second,
		DisableKeepAlives:     true,
	}
	client := &http.Client{
		Transport: transport,
		Timeout:   9 * time.Second,
		CheckRedirect: func(_ *http.Request, _ []*http.Request) error {
			return http.ErrUseLastResponse
		},
	}
	defer transport.CloseIdleConnections()

	ctx, cancel := context.WithTimeout(context.Background(), 9*time.Second)
	defer cancel()
	request, err := http.NewRequestWithContext(ctx, http.MethodGet, parsedTarget.String(), nil)
	if err != nil {
		return fmt.Errorf("ساخت درخواست تست اتصال ناموفق بود (ERR-TUNNEL-VERIFY)")
	}
	request.Header.Set("User-Agent", "SpeedllConnect-Windows/1.13.1")
	response, err := client.Do(request)
	if err != nil {
		return fmt.Errorf("تست عبور ترافیک از تونل ناموفق بود (ERR-TUNNEL-VERIFY): %w", err)
	}
	defer response.Body.Close()
	_, _ = io.Copy(io.Discard, io.LimitReader(response.Body, 4096))
	if response.StatusCode != http.StatusNoContent && response.StatusCode != http.StatusOK {
		return fmt.Errorf("تست اتصال پاسخ غیرمنتظره %d داد (ERR-TUNNEL-VERIFY)", response.StatusCode)
	}
	return nil
}
