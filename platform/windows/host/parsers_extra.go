package main

import (
	"encoding/base64"
	"fmt"
	"net/url"
	"strconv"
	"strings"
)

func decodeBase64Flexible(raw string) ([]byte, error) {
	trimmed := strings.TrimSpace(raw)
	trimmed = strings.ReplaceAll(trimmed, "-", "+")
	trimmed = strings.ReplaceAll(trimmed, "_", "/")
	for len(trimmed)%4 != 0 {
		trimmed += "="
	}
	return base64.StdEncoding.DecodeString(trimmed)
}

func splitEndpointHostPort(raw string, defaultPort int) (string, int, bool) {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return "", 0, false
	}
	if strings.HasPrefix(trimmed, "[") {
		closeIndex := strings.Index(trimmed, "]")
		if closeIndex <= 1 {
			return "", 0, false
		}
		host := trimmed[1:closeIndex]
		rest := strings.TrimSpace(trimmed[closeIndex+1:])
		port := defaultPort
		if strings.HasPrefix(rest, ":") {
			parsed, err := strconv.Atoi(strings.TrimPrefix(rest, ":"))
			if err != nil {
				return "", 0, false
			}
			port = parsed
		}
		return host, port, port > 0 && port <= 65535
	}
	lastColon := strings.LastIndex(trimmed, ":")
	if lastColon <= 0 {
		return trimmed, defaultPort, true
	}
	host := trimmed[:lastColon]
	port, err := strconv.Atoi(trimmed[lastColon+1:])
	if err != nil {
		return trimmed, defaultPort, true
	}
	if port < 1 || port > 65535 {
		return "", 0, false
	}
	return host, port, true
}

func queryValue(query url.Values, keys ...string) string {
	for _, key := range keys {
		if value := strings.TrimSpace(query.Get(key)); value != "" {
			return value
		}
	}
	return ""
}

func parseWireguardURI(rawLine string) (*ServerProfile, bool) {
	line := strings.TrimSpace(rawLine)
	lower := strings.ToLower(line)
	if !strings.HasPrefix(lower, "wireguard://") && !strings.HasPrefix(lower, "wg://") {
		return nil, false
	}
	if strings.HasPrefix(lower, "wg://") {
		line = "wireguard://" + line[5:]
	}

	beforeFragment := line
	remark := ""
	if hashIndex := strings.Index(line, "#"); hashIndex >= 0 {
		beforeFragment = line[:hashIndex]
		if decoded, err := url.QueryUnescape(line[hashIndex+1:]); err == nil {
			remark = strings.TrimSpace(decoded)
		} else {
			remark = strings.TrimSpace(line[hashIndex+1:])
		}
	}

	authorityAndQuery := strings.TrimPrefix(beforeFragment, "wireguard://")
	rawQuery := ""
	if queryIndex := strings.Index(authorityAndQuery, "?"); queryIndex >= 0 {
		rawQuery = authorityAndQuery[queryIndex+1:]
		authorityAndQuery = authorityAndQuery[:queryIndex]
	}
	query, _ := url.ParseQuery(rawQuery)

	privateKey := ""
	endpoint := authorityAndQuery
	if atIndex := strings.LastIndex(authorityAndQuery, "@"); atIndex >= 0 {
		privateKey = authorityAndQuery[:atIndex]
		endpoint = authorityAndQuery[atIndex+1:]
	}
	if decoded, err := url.QueryUnescape(privateKey); err == nil {
		privateKey = decoded
	}
	if privateKey == "" {
		privateKey = queryValue(query, "privatekey", "private_key", "privateKey", "secretkey", "secret_key")
	}
	publicKey := queryValue(query, "publickey", "public_key", "publicKey", "peer_public_key", "peerPublicKey")
	if privateKey == "" || publicKey == "" {
		return nil, false
	}

	host, port, ok := splitEndpointHostPort(endpoint, 51820)
	if !ok || host == "" {
		return nil, false
	}
	if remark == "" {
		remark = host
	}
	addresses := queryValue(query, "address", "ip", "local_address", "localAddress")
	if addresses == "" {
		addresses = "172.16.0.2/32"
	}
	addressList := []string{}
	for _, item := range strings.Split(addresses, ",") {
		if trimmed := strings.TrimSpace(item); trimmed != "" {
			addressList = append(addressList, normalizeAddress(trimmed))
		}
	}
	mtu := 1408
	if rawMtu := queryValue(query, "mtu"); rawMtu != "" {
		if parsed, err := strconv.Atoi(rawMtu); err == nil && parsed > 0 {
			mtu = parsed
		}
	}

	extra := map[string]interface{}{
		"privateKey":   privateKey,
		"publicKey":    publicKey,
		"localAddress": addressList,
		"mtu":          mtu,
	}
	if preSharedKey := queryValue(query, "presharedkey", "pre_shared_key", "preshared_key", "preSharedKey", "psk"); preSharedKey != "" {
		extra["preSharedKey"] = preSharedKey
	}
	if reserved := queryValue(query, "reserved"); reserved != "" {
		extra["reserved"] = reserved
	}

	cc, emoji, fa, en := resolveCountry(remark, host)
	return &ServerProfile{
		ID:            "wg_" + stableHash(line),
		DisplayName:   remark,
		Protocol:      "wireguard",
		ServerAddress: host,
		ServerPort:    port,
		CountryCode:   cc,
		FlagEmoji:     emoji,
		CountryFa:     fa,
		CountryEn:     en,
		TransportTag:  "WIREGUARD",
		IsInfoNode:    isInfoNode(host, port, ""),
		Extra:         extra,
	}, true
}

func parseWireguardINI(content string) (*ServerProfile, bool) {
	lower := strings.ToLower(content)
	if !strings.Contains(lower, "[interface]") || !strings.Contains(lower, "[peer]") {
		return nil, false
	}
	section := ""
	interfaceValues := map[string]string{}
	peerValues := map[string]string{}
	commentName := ""
	for _, rawLine := range strings.Split(strings.ReplaceAll(content, "\r\n", "\n"), "\n") {
		line := strings.TrimSpace(rawLine)
		if line == "" {
			continue
		}
		if strings.HasPrefix(line, "#") || strings.HasPrefix(line, ";") {
			if commentName == "" {
				candidate := strings.TrimSpace(line[1:])
				if candidate != "" && len(candidate) <= 64 {
					commentName = candidate
				}
			}
			continue
		}
		if strings.HasPrefix(line, "[") && strings.HasSuffix(line, "]") {
			section = strings.ToLower(strings.TrimSpace(line[1 : len(line)-1]))
			continue
		}
		separator := strings.Index(line, "=")
		if separator <= 0 {
			continue
		}
		key := strings.ToLower(strings.TrimSpace(line[:separator]))
		value := strings.TrimSpace(line[separator+1:])
		switch section {
		case "interface":
			interfaceValues[key] = value
		case "peer":
			peerValues[key] = value
		}
	}

	privateKey := interfaceValues["privatekey"]
	publicKey := peerValues["publickey"]
	endpoint := peerValues["endpoint"]
	if privateKey == "" || publicKey == "" || endpoint == "" {
		return nil, false
	}
	host, port, ok := splitEndpointHostPort(endpoint, 51820)
	if !ok || host == "" {
		return nil, false
	}
	addresses := interfaceValues["address"]
	if addresses == "" {
		addresses = "172.16.0.2/32"
	}
	addressList := []string{}
	for _, item := range strings.Split(addresses, ",") {
		if trimmed := strings.TrimSpace(item); trimmed != "" {
			addressList = append(addressList, normalizeAddress(trimmed))
		}
	}
	mtu := 1408
	if parsed, err := strconv.Atoi(interfaceValues["mtu"]); err == nil && parsed > 0 {
		mtu = parsed
	}
	displayName := commentName
	if displayName == "" {
		displayName = fmt.Sprintf("%s:%d", host, port)
	}
	extra := map[string]interface{}{
		"privateKey":   privateKey,
		"publicKey":    publicKey,
		"localAddress": addressList,
		"mtu":          mtu,
	}
	if preSharedKey := peerValues["presharedkey"]; preSharedKey != "" {
		extra["preSharedKey"] = preSharedKey
	}
	if reserved := interfaceValues["reserved"]; reserved != "" {
		extra["reserved"] = reserved
	} else if reserved := peerValues["reserved"]; reserved != "" {
		extra["reserved"] = reserved
	}
	cc, emoji, fa, en := resolveCountry(displayName, host)
	return &ServerProfile{
		ID:            "wg_" + stableHash(content),
		DisplayName:   displayName,
		Protocol:      "wireguard",
		ServerAddress: host,
		ServerPort:    port,
		CountryCode:   cc,
		FlagEmoji:     emoji,
		CountryFa:     fa,
		CountryEn:     en,
		TransportTag:  "WIREGUARD",
		IsInfoNode:    isInfoNode(host, port, ""),
		Extra:         extra,
	}, true
}

func parseShadowsocksLegacy(rawLine string) (*ServerProfile, bool) {
	line := strings.TrimSpace(rawLine)
	lower := strings.ToLower(line)
	if !strings.HasPrefix(lower, "ss://") {
		return nil, false
	}
	beforeFragment := line
	remark := ""
	if hashIndex := strings.Index(line, "#"); hashIndex >= 0 {
		beforeFragment = line[:hashIndex]
		if decoded, err := url.QueryUnescape(line[hashIndex+1:]); err == nil {
			remark = strings.TrimSpace(decoded)
		}
	}
	payload := strings.TrimPrefix(beforeFragment, "ss://")
	if strings.Contains(payload, "@") {
		return nil, false
	}
	decoded, err := decodeBase64Flexible(payload)
	if err != nil {
		return nil, false
	}
	text := string(decoded)
	atIndex := strings.LastIndex(text, "@")
	if atIndex <= 0 {
		return nil, false
	}
	credentials := text[:atIndex]
	host, port, ok := splitEndpointHostPort(text[atIndex+1:], 8388)
	if !ok || host == "" {
		return nil, false
	}
	colonIndex := strings.Index(credentials, ":")
	if colonIndex <= 0 {
		return nil, false
	}
	method := credentials[:colonIndex]
	password := credentials[colonIndex+1:]
	if remark == "" {
		remark = host
	}
	extra := map[string]interface{}{
		"method":   method,
		"password": password,
	}
	cc, emoji, fa, en := resolveCountry(remark, host)
	return &ServerProfile{
		ID:            "shadowsocks_" + stableHash(line),
		DisplayName:   remark,
		Protocol:      "shadowsocks",
		ServerAddress: host,
		ServerPort:    port,
		CountryCode:   cc,
		FlagEmoji:     emoji,
		CountryFa:     fa,
		CountryEn:     en,
		TransportTag:  "SHADOWSOCKS",
		IsInfoNode:    isInfoNode(host, port, ""),
		Extra:         extra,
	}, true
}
