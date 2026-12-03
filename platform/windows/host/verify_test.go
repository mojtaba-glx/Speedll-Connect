package main

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

func TestVerifyTunnelViaProxyAccepts204(t *testing.T) {
	proxy := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/generate_204" {
			t.Errorf("unexpected proxy path: %s", r.URL.Path)
		}
		w.WriteHeader(http.StatusNoContent)
	}))
	defer proxy.Close()

	if err := verifyTunnelViaProxy(strings.TrimPrefix(proxy.URL, "http://"), "http://example.test/generate_204"); err != nil {
		t.Fatalf("expected success, got %v", err)
	}
}

func TestVerifyTunnelViaProxyRejectsUnexpectedStatus(t *testing.T) {
	proxy := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		w.WriteHeader(http.StatusInternalServerError)
	}))
	defer proxy.Close()

	if err := verifyTunnelViaProxy(strings.TrimPrefix(proxy.URL, "http://"), "http://example.test/generate_204"); err == nil {
		t.Fatal("expected verification failure")
	}
}

func TestVerifyTunnelViaProxyRejectsInvalidTarget(t *testing.T) {
	if err := verifyTunnelViaProxy("127.0.0.1:1", "file:///etc/passwd"); err == nil {
		t.Fatal("expected invalid scheme rejection")
	}
}
