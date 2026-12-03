package main

import (
	"net/http"
	"testing"
)

func TestParseSubscriptionUserInfo(t *testing.T) {
	upload, download, total, expire := parseSubscriptionUserInfo(
		"upload=1024; download=2048; total=1048576; expire=1767225600",
	)
	if upload != 1024 || download != 2048 || total != 1048576 || expire != 1767225600 {
		t.Fatalf("unexpected values: %d %d %d %d", upload, download, total, expire)
	}
}

func TestApplySubscriptionHeaders(t *testing.T) {
	headers := http.Header{}
	headers.Set("Subscription-Userinfo", "upload=1; download=2; total=3; expire=4")
	headers.Set("Profile-Title", "Test Subscription")
	subscription := SubscriptionSource{}
	applySubscriptionHeaders(&subscription, headers)
	if subscription.UploadBytes != 1 || subscription.DownloadBytes != 2 ||
		subscription.TotalBytes != 3 || subscription.ExpireUnix != 4 {
		t.Fatalf("unexpected userinfo: %#v", subscription)
	}
	if subscription.SubscriberName != "Test Subscription" {
		t.Fatalf("unexpected subscriber name: %q", subscription.SubscriberName)
	}
}

func TestDefaultRoutingOptionsEnablesVerificationAndIPv6(t *testing.T) {
	options := defaultRoutingOptions()
	if !options.VerifyConnection {
		t.Fatal("verification should default to enabled")
	}
	if options.VerifyUrl != defaultVerifyURL {
		t.Fatalf("unexpected verify url: %q", options.VerifyUrl)
	}
	if !options.EnableIpv6 {
		t.Fatal("IPv6 should default to enabled")
	}
	if !options.BypassLan || !options.BypassIranDomains {
		t.Fatal("domestic bypass should default to enabled")
	}
}
