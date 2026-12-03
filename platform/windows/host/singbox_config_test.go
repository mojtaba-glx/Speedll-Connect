package main

import (
	"encoding/json"
	"os"
	"os/exec"
	"path/filepath"
	"testing"
)

func sanitizedProfiles() []ServerProfile {
	return []ServerProfile{
		{
			ID: "vless-tls", DisplayName: "VLESS TLS", Protocol: "vless",
			ServerAddress: "198.51.100.10", ServerPort: 443,
			Extra: map[string]interface{}{
				"uuid":     "00000000-0000-0000-0000-000000000001",
				"security": "tls", "sni": "example.test", "type": "ws",
				"path": "/ws?ed=2048", "host": "cdn.example.test", "alpn": "h2,http/1.1",
			},
		},
		{
			ID: "vless-reality", DisplayName: "VLESS Reality", Protocol: "vless",
			ServerAddress: "198.51.100.11", ServerPort: 443,
			Extra: map[string]interface{}{
				"uuid":     "00000000-0000-0000-0000-000000000002",
				"security": "reality", "sni": "example.test", "flow": "xtls-rprx-vision",
				"pbk": "xTIBA5rboUvnH4htodjb6e697QjLERt1NAB4mZqp8Dg=",
				"sid": "0123456789abcdef", "fp": "chrome", "type": "tcp",
			},
		},
		{
			ID: "vmess-ws", DisplayName: "VMess WS", Protocol: "vmess",
			ServerAddress: "198.51.100.12", ServerPort: 443,
			Extra: map[string]interface{}{
				"uuid":     "00000000-0000-0000-0000-000000000003",
				"security": "tls", "scy": "auto", "aid": "0",
				"type": "ws", "path": "/vm", "host": "vm.example.test",
			},
		},
		{
			ID: "trojan", DisplayName: "Trojan", Protocol: "trojan",
			ServerAddress: "198.51.100.13", ServerPort: 443,
			Extra: map[string]interface{}{
				"password": "test-password", "sni": "example.test", "type": "grpc",
				"serviceName": "svc",
			},
		},
		{
			ID: "ss", DisplayName: "Shadowsocks", Protocol: "shadowsocks",
			ServerAddress: "198.51.100.14", ServerPort: 8388,
			Extra: map[string]interface{}{
				"method": "aes-256-gcm", "password": "test-password",
			},
		},
		{
			ID: "hy2", DisplayName: "Hysteria2", Protocol: "hysteria2",
			ServerAddress: "198.51.100.15", ServerPort: 443,
			Extra: map[string]interface{}{
				"auth": "test-password", "sni": "example.test", "mport": "443,8443-8445",
				"obfs": "salamander", "obfsPassword": "obfs-password",
				"upMbps": 100, "downMbps": 200, "alpn": "h3",
			},
		},
		{
			ID: "hy1", DisplayName: "Hysteria", Protocol: "hysteria",
			ServerAddress: "198.51.100.16", ServerPort: 443,
			Extra: map[string]interface{}{
				"auth": "test-password", "sni": "example.test",
				"upMbps": 100, "downMbps": 200, "obfs": "xplus",
			},
		},
		{
			ID: "tuic", DisplayName: "TUIC", Protocol: "tuic",
			ServerAddress: "198.51.100.17", ServerPort: 443,
			Extra: map[string]interface{}{
				"uuid":     "00000000-0000-0000-0000-000000000004",
				"password": "test-password", "sni": "example.test",
				"congestion_control": "bbr", "udp_relay_mode": "native",
				"udp_over_stream": "1", "zero_rtt_handshake": "1", "alpn": "h3",
			},
		},
		{
			ID: "anytls", DisplayName: "AnyTLS", Protocol: "anytls",
			ServerAddress: "198.51.100.18", ServerPort: 443,
			Extra: map[string]interface{}{
				"password": "test-password", "sni": "example.test", "alpn": "h2",
			},
		},
		{
			ID: "wg", DisplayName: "WireGuard", Protocol: "wireguard",
			ServerAddress: "198.51.100.19", ServerPort: 51820,
			Extra: map[string]interface{}{
				"privateKey":   "yAnz5TF+lXXJte14tji3zlMNq+hd2rYUIgJBgB3fBmk=",
				"publicKey":    "xTIBA5rboUvnH4htodjb6e697QjLERt1NAB4mZqp8Dg=",
				"localAddress": []string{"172.16.0.2/32", "fd00::2/128"},
				"mtu":          1408, "reserved": "1,2,3",
			},
		},
	}
}

func routingVariants() []RoutingOptions {
	return []RoutingOptions{
		{
			BypassLan: true, BypassIranDomains: true,
			CustomDirectDomains: []string{"example.ir"},
			CustomDirectCidrs:   []string{"203.0.113.0/24"},
			RemoteDnsServer:     "1.1.1.1", DirectDnsServer: "8.8.8.8",
			EnableTrafficSniffing: true, EnableMux: false, UseTunMode: false,
			EnableIpv6: true, VerifyConnection: true, VerifyUrl: defaultVerifyURL,
		},
		{
			BypassLan: true, BypassIranDomains: false,
			RemoteDnsServer:       "https://dns.example.test/dns-query",
			DirectDnsServer:       "tls://1.1.1.1",
			EnableTrafficSniffing: false, EnableMux: true, UseTunMode: true,
			EnableIpv6: false, VerifyConnection: false,
		},
	}
}

func TestBuildSingboxConfigPassesCoreCheck(t *testing.T) {
	binary := os.Getenv("SINGBOX_BIN")
	if binary == "" {
		t.Skip("SINGBOX_BIN is not set")
	}
	for _, profile := range sanitizedProfiles() {
		for index, routing := range routingVariants() {
			t.Run(profile.ID+"-"+string(rune('a'+index)), func(t *testing.T) {
				config := buildSingboxConfig(profile, routing, 2080)
				raw, err := json.MarshalIndent(config, "", "  ")
				if err != nil {
					t.Fatalf("marshal config: %v", err)
				}
				path := filepath.Join(t.TempDir(), "config.json")
				if err := os.WriteFile(path, raw, 0600); err != nil {
					t.Fatalf("write config: %v", err)
				}
				command := exec.Command(binary, "check", "-c", path)
				if output, err := command.CombinedOutput(); err != nil {
					t.Fatalf("sing-box check failed: %v\n%s\n%s", err, output, raw)
				}
			})
		}
	}
}

func TestParseSupportedProtocols(t *testing.T) {
	cases := []struct {
		input    string
		protocol string
	}{
		{"tuic://00000000-0000-0000-0000-000000000001:pass@example.test:443?sni=example.test#TUIC", "tuic"},
		{"anytls://pass@example.test:443?sni=example.test#AnyTLS", "anytls"},
		{"hysteria://example.test:443?auth=pass&peer=example.test#Hysteria", "hysteria"},
		{"hysteria2://pass@example.test:443?sni=example.test&obfs=salamander&obfs-password=x#HY2", "hysteria2"},
		{"wireguard://yAnz5TF+lXXJte14tji3zlMNq+hd2rYUIgJBgB3fBmk=@example.test:51820?publickey=xTIBA5rboUvnH4htodjb6e697QjLERt1NAB4mZqp8Dg%3D&address=172.16.0.2/32#WG", "wireguard"},
		{"ss://YWVzLTI1Ni1nY206cGFzcw==@example.test:8388#SS", "shadowsocks"},
		{"ss://YWVzLTI1Ni1nY206cGFzc0BleGFtcGxlLnRlc3Q6ODM4OA==#SS-Legacy", "shadowsocks"},
	}
	for _, testCase := range cases {
		profile, ok := parseSingleURI(testCase.input)
		if !ok {
			t.Fatalf("failed to parse %q", testCase.input)
		}
		if profile.Protocol != testCase.protocol {
			t.Fatalf("expected %s, got %s for %q", testCase.protocol, profile.Protocol, testCase.input)
		}
	}
}

func TestParseWireguardINI(t *testing.T) {
	content := `# Sanitized WireGuard
[Interface]
PrivateKey = yAnz5TF+lXXJte14tji3zlMNq+hd2rYUIgJBgB3fBmk=
Address = 172.16.0.2/32, fd00::2/128
MTU = 1408

[Peer]
PublicKey = xTIBA5rboUvnH4htodjb6e697QjLERt1NAB4mZqp8Dg=
Endpoint = example.test:51820
AllowedIPs = 0.0.0.0/0, ::/0
`
	profiles := parseSubscriptionPayload(content)
	if len(profiles) != 1 || profiles[0].Protocol != "wireguard" {
		t.Fatalf("expected one WireGuard profile, got %#v", profiles)
	}
}

func TestValidateProfileSupportRejectsXHTTP(t *testing.T) {
	profile := ServerProfile{
		ID: "xhttp", DisplayName: "XHTTP", Protocol: "vless",
		ServerAddress: "198.51.100.20", ServerPort: 443,
		Extra: map[string]interface{}{
			"uuid": "00000000-0000-0000-0000-000000000020",
			"type": "xhttp", "path": "/xhttp", "host": "example.test",
		},
	}
	if err := validateProfileSupport(profile); err == nil {
		t.Fatal("expected XHTTP profile to be rejected")
	}
	profile.Extra["type"] = "ws"
	if err := validateProfileSupport(profile); err != nil {
		t.Fatalf("expected ws profile to be accepted, got %v", err)
	}
}
