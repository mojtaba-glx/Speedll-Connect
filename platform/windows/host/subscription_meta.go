package main

import (
	"net/http"
	"strconv"
	"strings"
)

func parseSubscriptionUserInfo(raw string) (upload, download, total, expire int64) {
	for _, part := range strings.Split(raw, ";") {
		keyValue := strings.SplitN(strings.TrimSpace(part), "=", 2)
		if len(keyValue) != 2 {
			continue
		}
		value, err := strconv.ParseInt(strings.TrimSpace(keyValue[1]), 10, 64)
		if err != nil {
			continue
		}
		switch strings.ToLower(strings.TrimSpace(keyValue[0])) {
		case "upload":
			upload = value
		case "download":
			download = value
		case "total":
			total = value
		case "expire":
			expire = value
		}
	}
	return upload, download, total, expire
}

func decodeProfileTitle(raw string) string {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return ""
	}
	if decoded, err := decodeBase64Flexible(trimmed); err == nil {
		text := strings.TrimSpace(string(decoded))
		if text != "" && isPrintableText(text) {
			return text
		}
	}
	return trimmed
}

func isPrintableText(text string) bool {
	for _, char := range text {
		if char < 0x20 || char == 0x7f {
			return false
		}
	}
	return true
}

func applySubscriptionHeaders(subscription *SubscriptionSource, headers http.Header) {
	if subscription == nil {
		return
	}
	if raw := headers.Get("Subscription-Userinfo"); raw != "" {
		upload, download, total, expire := parseSubscriptionUserInfo(raw)
		subscription.UploadBytes = upload
		subscription.DownloadBytes = download
		subscription.TotalBytes = total
		subscription.ExpireUnix = expire
	}
	if title := decodeProfileTitle(headers.Get("Profile-Title")); title != "" {
		subscription.SubscriberName = title
	}
}
