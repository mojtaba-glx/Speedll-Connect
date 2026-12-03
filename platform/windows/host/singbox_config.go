package main

import (
	"encoding/base64"
	"errors"
	"fmt"
	"net"
	"net/url"
	"strconv"
	"strings"
)

// extraValue looks up a profile extra field using the first matching key,
// falling back to a case-insensitive match for subscriptions that preserve
// query parameter casing.
func extraValue(p ServerProfile, keys ...string) interface{} {
	for _, key := range keys {
		if value, ok := p.Extra[key]; ok && value != nil {
			return value
		}
	}
	for extraKey, value := range p.Extra {
		if value == nil {
			continue
		}
		for _, key := range keys {
			if strings.EqualFold(extraKey, key) {
				return value
			}
		}
	}
	return nil
}

func extraStr(p ServerProfile, keys ...string) string {
	value := extraValue(p, keys...)
	if value == nil {
		return ""
	}
	text := strings.TrimSpace(fmt.Sprintf("%v", value))
	if text == "<nil>" {
		return ""
	}
	return text
}

func extraBool(p ServerProfile, keys ...string) bool {
	value := extraValue(p, keys...)
	switch typed := value.(type) {
	case bool:
		return typed
	case string:
		switch strings.ToLower(strings.TrimSpace(typed)) {
		case "1", "true", "yes", "on":
			return true
		}
	case float64:
		return typed != 0
	case int:
		return typed != 0
	}
	return false
}

func extraInt(p ServerProfile, keys ...string) int {
	value := extraValue(p, keys...)
	switch typed := value.(type) {
	case int:
		return typed
	case float64:
		return int(typed)
	case string:
		parsed, _ := strconv.Atoi(strings.TrimSpace(typed))
		return parsed
	}
	return 0
}

func extraStrings(p ServerProfile, keys ...string) []string {
	value := extraValue(p, keys...)
	switch typed := value.(type) {
	case []string:
		return append([]string(nil), typed...)
	case []interface{}:
		result := make([]string, 0, len(typed))
		for _, item := range typed {
			text := strings.TrimSpace(fmt.Sprintf("%v", item))
			if text != "" && text != "<nil>" {
				result = append(result, text)
			}
		}
		return result
	case string:
		var result []string
		for _, item := range strings.Split(typed, ",") {
			text := strings.TrimSpace(item)
			if text != "" {
				result = append(result, text)
			}
		}
		return result
	}
	return nil
}

func normalizeBase64Key(raw string) string {
	trimmed := strings.TrimSpace(raw)
	trimmed = strings.ReplaceAll(trimmed, "+", "-")
	trimmed = strings.ReplaceAll(trimmed, "/", "_")
	return strings.TrimRight(trimmed, "=")
}

func buildTLSConfig(p ServerProfile, always bool, defaultALPN []string) map[string]interface{} {
	security := strings.ToLower(extraStr(p, "security"))
	tlsFlag := strings.ToLower(extraStr(p, "tls"))
	enabled := always || security == "tls" || security == "reality" ||
		tlsFlag == "tls" || tlsFlag == "true" || tlsFlag == "1"
	if !enabled {
		return nil
	}

	sni := extraStr(p, "sni", "peer", "host")
	if sni == "" {
		sni = p.ServerAddress
	}
	tls := map[string]interface{}{"enabled": true}
	if sni != "" {
		tls["server_name"] = sni
	}
	if extraBool(p, "insecure", "allowInsecure", "allow_insecure") {
		tls["insecure"] = true
	}

	alpn := extraStrings(p, "alpn")
	if len(alpn) == 0 && len(defaultALPN) > 0 {
		alpn = append([]string(nil), defaultALPN...)
	}
	if len(alpn) > 0 {
		tls["alpn"] = alpn
	}

	fingerprint := extraStr(p, "fingerprint", "fp")
	if fingerprint != "" {
		tls["utls"] = map[string]interface{}{
			"enabled":     true,
			"fingerprint": fingerprint,
		}
	}

	if security == "reality" {
		reality := map[string]interface{}{
			"enabled":    true,
			"public_key": normalizeBase64Key(extraStr(p, "pbk")),
		}
		if shortID := extraStr(p, "sid"); shortID != "" {
			reality["short_id"] = shortID
		}
		tls["reality"] = reality
	}

	return tls
}

func validateProfileSupport(p ServerProfile) error {
	transportType := strings.ToLower(extraStr(p, "type", "transportType", "network"))
	switch transportType {
	case "xhttp", "splithttp":
		return errors.New("ERR-XHTTP-UNSUPPORTED: ترنسپورت XHTTP توسط sing-box پشتیبانی نمی‌شود. / XHTTP transport is not supported by sing-box.")
	}
	return nil
}

func buildTransportConfig(p ServerProfile) map[string]interface{} {
	transportType := strings.ToLower(extraStr(p, "type", "transportType"))
	headerType := strings.ToLower(extraStr(p, "headerType"))
	host := extraStr(p, "host")
	rawPath := extraStr(p, "path")

	switch transportType {
	case "ws", "websocket":
		cleanPath := rawPath
		if cleanPath == "" {
			cleanPath = "/"
		}
		maxEarlyData := 0
		if queryIndex := strings.Index(cleanPath, "?"); queryIndex >= 0 {
			queryPart := cleanPath[queryIndex+1:]
			cleanPath = cleanPath[:queryIndex]
			if cleanPath == "" {
				cleanPath = "/"
			}
			if parsed, err := url.ParseQuery(queryPart); err == nil {
				if ed := parsed.Get("ed"); ed != "" {
					maxEarlyData, _ = strconv.Atoi(ed)
				}
			}
		}
		if maxEarlyData <= 0 {
			maxEarlyData = extraInt(p, "ed")
		}
		transport := map[string]interface{}{
			"type": "ws",
			"path": cleanPath,
		}
		if host == "" {
			host = extraStr(p, "sni", "peer")
		}
		if host != "" {
			transport["headers"] = map[string]interface{}{"Host": host}
		}
		if maxEarlyData > 0 {
			transport["max_early_data"] = maxEarlyData
			transport["early_data_header_name"] = "Sec-WebSocket-Protocol"
		}
		return transport
	case "grpc":
		serviceName := extraStr(p, "serviceName")
		if serviceName == "" {
			serviceName = rawPath
		}
		transport := map[string]interface{}{"type": "grpc"}
		if serviceName != "" {
			transport["service_name"] = serviceName
		}
		return transport
	case "httpupgrade":
		path := rawPath
		if path == "" {
			path = "/"
		}
		transport := map[string]interface{}{
			"type": "httpupgrade",
			"path": path,
		}
		if host != "" {
			transport["host"] = host
		}
		return transport
	case "quic":
		return map[string]interface{}{"type": "quic"}
	case "http", "h2":
		path := rawPath
		if path == "" {
			path = "/"
		}
		transport := map[string]interface{}{
			"type": "http",
			"path": path,
		}
		if host != "" {
			hosts := []string{}
			for _, item := range strings.Split(host, ",") {
				if trimmed := strings.TrimSpace(item); trimmed != "" {
					hosts = append(hosts, trimmed)
				}
			}
			if len(hosts) > 0 {
				transport["host"] = hosts
			}
		}
		return transport
	case "tcp":
		if headerType == "http" {
			path := rawPath
			if path == "" {
				path = "/"
			}
			return map[string]interface{}{
				"type": "http",
				"path": path,
			}
		}
	}
	return nil
}

func buildProxyEntry(p ServerProfile, enableMux bool) (map[string]interface{}, bool) {
	protocol := strings.ToLower(strings.TrimSpace(p.Protocol))
	switch protocol {
	case "ss":
		protocol = "shadowsocks"
	case "hy2":
		protocol = "hysteria2"
	}

	outbound := map[string]interface{}{
		"type":        protocol,
		"tag":         "proxy",
		"server":      p.ServerAddress,
		"server_port": p.ServerPort,
	}

	switch protocol {
	case "vless":
		outbound["uuid"] = extraStr(p, "uuid")
		outbound["packet_encoding"] = defaultString(extraStr(p, "packetEncoding", "packet_encoding"), "xudp")
		if flow := extraStr(p, "flow"); flow != "" {
			outbound["flow"] = flow
		}
		if tls := buildTLSConfig(p, false, nil); tls != nil {
			outbound["tls"] = tls
		}
		if transport := buildTransportConfig(p); transport != nil {
			outbound["transport"] = transport
		}
	case "vmess":
		outbound["uuid"] = extraStr(p, "uuid")
		security := extraStr(p, "scy")
		if security == "" {
			security = "auto"
		}
		outbound["security"] = security
		outbound["alter_id"] = extraInt(p, "alterId", "aid")
		outbound["packet_encoding"] = defaultString(extraStr(p, "packetEncoding", "packet_encoding"), "xudp")
		if tls := buildTLSConfig(p, false, nil); tls != nil {
			outbound["tls"] = tls
		}
		if transport := buildTransportConfig(p); transport != nil {
			outbound["transport"] = transport
		}
	case "trojan":
		outbound["password"] = extraStr(p, "password")
		security := strings.ToLower(extraStr(p, "security"))
		if tls := buildTLSConfig(p, security != "none", nil); tls != nil {
			outbound["tls"] = tls
		}
		if transport := buildTransportConfig(p); transport != nil {
			outbound["transport"] = transport
		}
	case "shadowsocks":
		method := extraStr(p, "method")
		if method == "" {
			method = "aes-256-gcm"
		}
		outbound["method"] = method
		outbound["password"] = extraStr(p, "password")
		plugin := extraStr(p, "plugin")
		pluginOpts := extraStr(p, "pluginOpts", "plugin_opts")
		if plugin != "" {
			if separator := strings.Index(plugin, ";"); separator >= 0 {
				if pluginOpts == "" {
					pluginOpts = strings.TrimSpace(plugin[separator+1:])
				}
				plugin = strings.TrimSpace(plugin[:separator])
			}
			if plugin == "simple-obfs" || plugin == "obfs" {
				plugin = "obfs-local"
			}
			outbound["plugin"] = plugin
			if pluginOpts != "" {
				outbound["plugin_opts"] = pluginOpts
			}
		}
		if extraBool(p, "udpOverTcp", "uot") {
			outbound["udp_over_tcp"] = true
		}
	case "hysteria2":
		outbound["password"] = defaultString(extraStr(p, "auth", "password"), "")
		if ports := normalizeHysteriaPorts(extraStr(p, "mport")); len(ports) > 0 {
			outbound["server_ports"] = ports
		}
		if up := extraInt(p, "upMbps", "up_mbps", "up"); up > 0 {
			outbound["up_mbps"] = up
		}
		if down := extraInt(p, "downMbps", "down_mbps", "down"); down > 0 {
			outbound["down_mbps"] = down
		}
		if obfs := extraStr(p, "obfs"); obfs != "" {
			obfsConfig := map[string]interface{}{"type": obfs}
			if password := extraStr(p, "obfsPassword", "obfs-password"); password != "" {
				obfsConfig["password"] = password
			}
			outbound["obfs"] = obfsConfig
		}
		if tls := buildTLSConfig(p, true, nil); tls != nil {
			outbound["tls"] = tls
		}
	case "hysteria":
		if auth := extraStr(p, "auth", "auth_str"); auth != "" {
			outbound["auth_str"] = auth
		}
		if up := extraInt(p, "upMbps", "up_mbps", "up"); up > 0 {
			outbound["up_mbps"] = up
		}
		if down := extraInt(p, "downMbps", "down_mbps", "down"); down > 0 {
			outbound["down_mbps"] = down
		}
		if obfs := extraStr(p, "obfs"); obfs != "" {
			outbound["obfs"] = obfs
		}
		if tls := buildTLSConfig(p, true, nil); tls != nil {
			outbound["tls"] = tls
		}
	case "tuic":
		outbound["uuid"] = extraStr(p, "uuid")
		outbound["password"] = extraStr(p, "password")
		if congestion := extraStr(p, "congestionControl", "congestion_control"); congestion != "" {
			outbound["congestion_control"] = congestion
		}
		udpOverStream := extraBool(p, "udpOverStream", "udp_over_stream")
		if relayMode := extraStr(p, "udpRelayMode", "udp_relay_mode"); relayMode != "" && !udpOverStream {
			outbound["udp_relay_mode"] = relayMode
		}
		if udpOverStream {
			outbound["udp_over_stream"] = true
		}
		if extraBool(p, "zeroRttHandshake", "zero_rtt_handshake") {
			outbound["zero_rtt_handshake"] = true
		}
		if tls := buildTLSConfig(p, true, []string{"h3"}); tls != nil {
			outbound["tls"] = tls
		}
	case "anytls":
		outbound["password"] = extraStr(p, "password")
		if tls := buildTLSConfig(p, true, nil); tls != nil {
			outbound["tls"] = tls
		}
	case "wireguard":
		addresses := extraStrings(p, "localAddress", "address")
		if len(addresses) == 0 {
			addresses = []string{"172.16.0.2/32"}
		}
		normalizedAddresses := make([]string, 0, len(addresses))
		for _, address := range addresses {
			normalizedAddresses = append(normalizedAddresses, normalizeAddress(address))
		}
		mtu := extraInt(p, "mtu")
		if mtu <= 0 {
			mtu = 1408
		}
		peer := map[string]interface{}{
			"address":     p.ServerAddress,
			"port":        p.ServerPort,
			"public_key":  extraStr(p, "publicKey", "public_key", "peer_public_key"),
			"allowed_ips": []string{"0.0.0.0/0", "::/0"},
		}
		if preSharedKey := extraStr(p, "preSharedKey", "pre_shared_key", "presharedKey", "psk"); preSharedKey != "" {
			peer["pre_shared_key"] = preSharedKey
		}
		if reserved := parseReserved(extraStr(p, "reserved")); len(reserved) == 3 {
			peer["reserved"] = reserved
		}
		endpoint := map[string]interface{}{
			"type":        "wireguard",
			"tag":         "proxy",
			"address":     normalizedAddresses,
			"private_key": extraStr(p, "privateKey", "private_key"),
			"mtu":         mtu,
			"peers":       []map[string]interface{}{peer},
		}
		return endpoint, true
	}

	flow := strings.ToLower(extraStr(p, "flow"))
	hasVision := strings.Contains(flow, "vision")
	if enableMux && !hasVision {
		switch protocol {
		case "vless", "vmess", "trojan", "shadowsocks":
			outbound["multiplex"] = map[string]interface{}{
				"enabled":         true,
				"protocol":        "smux",
				"max_connections": 4,
				"padding":         false,
			}
		}
	}

	return outbound, false
}

func defaultString(value, fallback string) string {
	if strings.TrimSpace(value) == "" {
		return fallback
	}
	return value
}

func normalizeAddress(raw string) string {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return "172.16.0.2/32"
	}
	if strings.Contains(trimmed, "/") {
		return trimmed
	}
	if strings.Contains(trimmed, ":") {
		return trimmed + "/128"
	}
	return trimmed + "/32"
}

func parseReserved(raw string) []int {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return nil
	}
	parts := strings.Split(trimmed, ",")
	if len(parts) == 3 {
		result := make([]int, 0, 3)
		for _, part := range parts {
			value, err := strconv.Atoi(strings.TrimSpace(part))
			if err != nil || value < 0 || value > 255 {
				return nil
			}
			result = append(result, value)
		}
		return result
	}
	padded := strings.ReplaceAll(strings.ReplaceAll(trimmed, "-", "+"), "_", "/")
	for len(padded)%4 != 0 {
		padded += "="
	}
	decoded, err := base64.StdEncoding.DecodeString(padded)
	if err != nil || len(decoded) != 3 {
		return nil
	}
	return []int{int(decoded[0]), int(decoded[1]), int(decoded[2])}
}

func normalizeHysteriaPorts(raw string) []string {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return nil
	}
	var result []string
	for _, item := range strings.Split(trimmed, ",") {
		clean := strings.ReplaceAll(strings.TrimSpace(item), "-", ":")
		if clean == "" {
			continue
		}
		parts := strings.Split(clean, ":")
		valid := true
		for _, part := range parts {
			port, err := strconv.Atoi(part)
			if err != nil || port < 1 || port > 65535 {
				valid = false
				break
			}
		}
		if valid {
			if len(parts) == 1 {
				clean = clean + ":" + clean
			}
			result = append(result, clean)
		}
	}
	return result
}

func dnsServerEntry(raw, tag, detour string) map[string]interface{} {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" || strings.EqualFold(trimmed, "local") || trimmed == "178.22.122.100" {
		return map[string]interface{}{
			"type": "local",
			"tag":  tag,
		}
	}

	if strings.Contains(trimmed, "://") {
		parsed, err := url.Parse(trimmed)
		if err == nil && parsed.Hostname() != "" {
			scheme := strings.ToLower(parsed.Scheme)
			switch scheme {
			case "udp", "tcp", "tls", "https", "h3":
				host := parsed.Hostname()
				port := parsed.Port()
				if port == "" {
					switch scheme {
					case "https", "h3":
						port = "443"
					case "tls":
						port = "853"
					default:
						port = "53"
					}
				}
				entry := map[string]interface{}{
					"type":        scheme,
					"tag":         tag,
					"server":      host,
					"server_port": parsePort(port, 53),
				}
				if scheme == "https" || scheme == "h3" {
					path := parsed.Path
					if path == "" {
						path = "/dns-query"
					}
					if parsed.RawQuery != "" {
						path += "?" + parsed.RawQuery
					}
					entry["path"] = path
				}
				if net.ParseIP(host) == nil {
					entry["domain_resolver"] = "dns-local"
				}
				if detour != "" && detour != "direct" {
					entry["detour"] = detour
				}
				return entry
			}
		}
	}

	host := trimmed
	port := 53
	if strings.HasPrefix(trimmed, "[") {
		if splitHost, splitPort, err := net.SplitHostPort(trimmed); err == nil {
			host = strings.Trim(splitHost, "[]")
			port = parsePort(splitPort, 53)
		} else if strings.HasSuffix(trimmed, "]") {
			host = strings.Trim(trimmed, "[]")
		}
	} else if net.ParseIP(trimmed) == nil && strings.Count(trimmed, ":") == 1 {
		if splitHost, splitPort, err := net.SplitHostPort(trimmed); err == nil {
			host = splitHost
			port = parsePort(splitPort, 53)
		}
	}
	entry := map[string]interface{}{
		"type":        "udp",
		"tag":         tag,
		"server":      host,
		"server_port": port,
	}
	if net.ParseIP(host) == nil {
		entry["domain_resolver"] = "dns-local"
	}
	if detour != "" && detour != "direct" {
		entry["detour"] = detour
	}
	return entry
}

func parsePort(raw string, fallback int) int {
	value, err := strconv.Atoi(strings.TrimSpace(raw))
	if err != nil || value < 1 || value > 65535 {
		return fallback
	}
	return value
}

func buildDNSConfig(r RoutingOptions) map[string]interface{} {
	directDomains := []string{}
	if r.BypassLan {
		directDomains = append(directDomains, ".local", ".lan", ".home.arpa", "localhost")
	}
	if r.BypassIranDomains {
		directDomains = append(directDomains, ".ir")
	}
	for _, domain := range r.CustomDirectDomains {
		if trimmed := strings.TrimSpace(domain); trimmed != "" {
			directDomains = append(directDomains, trimmed)
		}
	}

	dns := map[string]interface{}{
		"servers": []map[string]interface{}{
			dnsServerEntry(r.RemoteDnsServer, "dns-remote", "proxy"),
			map[string]interface{}{
				"type": "local",
				"tag":  "dns-local",
			},
			dnsServerEntry(r.DirectDnsServer, "dns-direct", ""),
		},
		"final": "dns-remote",
	}
	if len(directDomains) > 0 {
		dns["rules"] = []map[string]interface{}{
			{
				"domain_suffix": directDomains,
				"server":        "dns-direct",
			},
		}
	}
	if r.EnableIpv6 {
		dns["strategy"] = "prefer_ipv6"
	} else {
		dns["strategy"] = "ipv4_only"
	}
	return dns
}

func buildRouteRules(r RoutingOptions) []map[string]interface{} {
	rules := []map[string]interface{}{
		{"port": []int{53}, "action": "hijack-dns"},
		{"protocol": "dns", "action": "hijack-dns"},
	}
	if r.EnableTrafficSniffing {
		rules = append(rules, map[string]interface{}{
			"action":  "sniff",
			"sniffer": []string{"tls", "http", "quic"},
			"timeout": "100ms",
		})
	}
	if r.BypassLan {
		rules = append(rules,
			map[string]interface{}{
				"ip_is_private": true,
				"outbound":      "direct",
			},
			map[string]interface{}{
				"ip_cidr":  []string{"10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "127.0.0.0/8", "100.64.0.0/10", "169.254.0.0/16", "fc00::/7", "fe80::/10", "::1/128"},
				"outbound": "direct",
			},
			map[string]interface{}{
				"domain_suffix": []string{".local", ".lan", ".home.arpa", "localhost"},
				"outbound":      "direct",
			},
		)
	}
	if r.BypassIranDomains {
		rules = append(rules, map[string]interface{}{
			"domain_suffix": []string{".ir"},
			"outbound":      "direct",
		})
	}
	if len(r.CustomDirectDomains) > 0 {
		rules = append(rules, map[string]interface{}{
			"domain_suffix": r.CustomDirectDomains,
			"outbound":      "direct",
		})
	}
	if len(r.CustomDirectCidrs) > 0 {
		rules = append(rules, map[string]interface{}{
			"ip_cidr":  r.CustomDirectCidrs,
			"outbound": "direct",
		})
	}
	return rules
}

func buildSingboxConfig(p ServerProfile, r RoutingOptions, listenPort int) map[string]interface{} {
	proxy, isEndpoint := buildProxyEntry(p, r.EnableMux)

	inbounds := []map[string]interface{}{
		{
			"type":        "mixed",
			"tag":         "mixed-in",
			"listen":      "127.0.0.1",
			"listen_port": listenPort,
		},
	}
	if r.UseTunMode {
		addresses := []string{"172.19.0.1/30"}
		if r.EnableIpv6 {
			addresses = append(addresses, "fdfe:dcba:9876::1/126")
		}
		inbounds = append(inbounds, map[string]interface{}{
			"type":           "tun",
			"tag":            "tun-in",
			"interface_name": "SpeedllTun",
			"address":        addresses,
			"mtu":            1400,
			"auto_route":     true,
			"strict_route":   true,
			"stack":          "system",
		})
	}

	outbounds := []map[string]interface{}{}
	endpoints := []map[string]interface{}{}
	if isEndpoint {
		endpoints = append(endpoints, proxy)
	} else {
		outbounds = append(outbounds, proxy)
	}
	outbounds = append(outbounds, map[string]interface{}{
		"type": "direct",
		"tag":  "direct",
	})

	config := map[string]interface{}{
		"log": map[string]interface{}{
			"level":     "warn",
			"timestamp": false,
		},
		"dns":       buildDNSConfig(r),
		"inbounds":  inbounds,
		"outbounds": outbounds,
		"route": map[string]interface{}{
			"auto_detect_interface":   true,
			"default_domain_resolver": "dns-direct",
			"rules":                   buildRouteRules(r),
			"final":                   "proxy",
		},
	}
	if len(endpoints) > 0 {
		config["endpoints"] = endpoints
	}
	return config
}
