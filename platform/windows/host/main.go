package main

import (
	"archive/zip"
	"bytes"
	"context"
	"crypto/sha256"
	_ "embed"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/url"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strconv"
	"strings"
	"sync"
	"time"
)

//go:embed ui.html
var embeddedUI []byte

type ServerProfile struct {
	ID            string                 `json:"id"`
	DisplayName   string                 `json:"displayName"`
	Protocol      string                 `json:"protocol"`
	ServerAddress string                 `json:"serverAddress"`
	ServerPort    int                    `json:"serverPort"`
	CountryCode   string                 `json:"countryCode"`
	FlagEmoji     string                 `json:"flagEmoji"`
	CountryFa     string                 `json:"countryFa"`
	CountryEn     string                 `json:"countryEn"`
	TransportTag  string                 `json:"transportTag"`
	IsInfoNode    bool                   `json:"isInfoNode"`
	Extra         map[string]interface{} `json:"extraParams"`
}

type SubscriptionSource struct {
	ID                string `json:"id"`
	Name              string `json:"name"`
	URL               string `json:"url"`
	LastStatusMessage string `json:"lastStatusMessage"`
	UploadBytes       int64  `json:"uploadBytes"`
	DownloadBytes     int64  `json:"downloadBytes"`
	TotalBytes        int64  `json:"totalBytes"`
	ExpireUnix        int64  `json:"expireUnix"`
	SubscriberName    string `json:"subscriberName"`
}

type RoutingOptions struct {
	BypassLan             bool     `json:"bypassLan"`
	BypassIranDomains     bool     `json:"bypassIranDomains"`
	CustomDirectDomains   []string `json:"customDirectDomains"`
	CustomDirectCidrs     []string `json:"customDirectCidrs"`
	RemoteDnsServer       string   `json:"remoteDnsServer"`
	DirectDnsServer       string   `json:"directDnsServer"`
	EnableTrafficSniffing bool     `json:"enableTrafficSniffing"`
	EnableMux             bool     `json:"enableMux"`
	UseTunMode            bool     `json:"useTunMode"`
	EnableIpv6            bool     `json:"enableIpv6"`
	VerifyConnection      bool     `json:"verifyConnection"`
	VerifyUrl             string   `json:"verifyUrl"`
}

type AppState struct {
	Phase              string               `json:"phase"`
	ConnectedSinceUnix int64                `json:"connectedSinceUnix"`
	ActiveProfileID    string               `json:"activeProfileId"`
	IsSmartMode        bool                 `json:"isSmartMode"`
	Language           string               `json:"language"`
	ThemePreset        string               `json:"themePreset"`
	LivePingMs         int                  `json:"livePingMs"`
	ProfilePings       map[string]int       `json:"profilePings"`
	PingHistory        []int                `json:"pingHistory"`
	Profiles           []ServerProfile      `json:"profiles"`
	Subscriptions      []SubscriptionSource `json:"subscriptions"`
	RoutingOptions     RoutingOptions       `json:"routingOptions"`
	ErrorMessage       string               `json:"errorMessage"`
	AppVersion         string               `json:"appVersion"`
	CoreVersion        string               `json:"coreVersion"`
	MixedPort          int                  `json:"mixedPort"`
	Verified           bool                 `json:"verified"`
	LastVerifiedUnix   int64                `json:"lastVerifiedUnix"`
}

var (
	mu               sync.Mutex
	state            AppState
	singboxCmd       *exec.Cmd
	activeCfg        string
	storagePath      string
	tunnelGeneration int
	proxyMu          sync.Mutex
	proxyManaged     bool
	proxySaved       *proxySnapshot
)

type proxySnapshot struct {
	enable            string
	enablePresent     bool
	server            string
	serverPresent     bool
	autoConfig        string
	autoConfigPresent bool
	override          string
	overridePresent   bool
}

func initDefaultState() {
	appData := os.Getenv("LOCALAPPDATA")
	if appData == "" {
		home, _ := os.UserHomeDir()
		appData = filepath.Join(home, ".config")
	}
	dir := filepath.Join(appData, "SpeedllConnect")
	_ = os.MkdirAll(dir, 0755)
	storagePath = filepath.Join(dir, "desktop_state_v1.json")

	state = AppState{
		Phase:          "disconnected",
		IsSmartMode:    false,
		Language:       "fa",
		ThemePreset:    "royalPurple",
		LivePingMs:     0,
		ProfilePings:   make(map[string]int),
		PingHistory:    []int{},
		Profiles:       []ServerProfile{},
		Subscriptions:  []SubscriptionSource{},
		RoutingOptions: defaultRoutingOptions(),
		AppVersion:     "1.13.1 (Build 22)",
		CoreVersion:    "sing-box v1.14.4",
		MixedPort:      2080,
	}

	raw, err := os.ReadFile(storagePath)
	if err == nil && len(raw) > 0 {
		plain, encrypted, decodeErr := decodeStateFile(raw)
		if decodeErr != nil {
			fmt.Fprintf(os.Stderr, "Speedll: state decryption failed: %v\n", decodeErr)
			return
		}
		var loaded AppState
		if json.Unmarshal(plain, &loaded) == nil {
			loaded.Phase = "disconnected"
			loaded.ConnectedSinceUnix = 0
			loaded.ErrorMessage = ""
			if loaded.ProfilePings == nil {
				loaded.ProfilePings = make(map[string]int)
			}
			if loaded.RoutingOptions.RemoteDnsServer == "" {
				loaded.RoutingOptions.RemoteDnsServer = "1.1.1.1"
			}
			if loaded.RoutingOptions.DirectDnsServer == "" {
				loaded.RoutingOptions.DirectDnsServer = "8.8.8.8"
			}
			if loaded.MixedPort <= 0 || loaded.MixedPort > 65535 {
				loaded.MixedPort = 2080
			}
			if loaded.RoutingOptions.VerifyUrl == "" {
				loaded.RoutingOptions.VerifyUrl = defaultVerifyURL
				loaded.RoutingOptions.VerifyConnection = true
				loaded.RoutingOptions.EnableIpv6 = true
			}
			loaded.Verified = false
			loaded.LastVerifiedUnix = 0
			loaded.AppVersion = "1.13.1 (Build 22)"
			loaded.CoreVersion = "sing-box v1.14.4"
			state = loaded
			if !encrypted && runtime.GOOS == "windows" {
				saveStateLocked()
			}
		}
	}
}

func defaultRoutingOptions() RoutingOptions {
	return RoutingOptions{
		BypassLan:             true,
		BypassIranDomains:     true,
		CustomDirectDomains:   []string{},
		CustomDirectCidrs:     []string{},
		RemoteDnsServer:       "1.1.1.1",
		DirectDnsServer:       "8.8.8.8",
		EnableTrafficSniffing: true,
		EnableMux:             false,
		UseTunMode:            false,
		EnableIpv6:            true,
		VerifyConnection:      true,
		VerifyUrl:             defaultVerifyURL,
	}
}

func saveStateLocked() {
	raw, err := json.MarshalIndent(state, "", "  ")
	if err != nil || storagePath == "" {
		return
	}
	encoded, err := encodeStateFile(raw)
	if err != nil {
		fmt.Fprintf(os.Stderr, "Speedll: state encryption failed: %v\n", err)
		return
	}
	if err := os.WriteFile(storagePath, encoded, 0600); err != nil {
		fmt.Fprintf(os.Stderr, "Speedll: state write failed: %v\n", err)
	}
}

func stableHash(input string) string {
	var h uint32 = 0x811c9dc5
	for i := 0; i < len(input); i++ {
		h ^= uint32(input[i])
		h *= 0x01000193
	}
	return fmt.Sprintf("%08x", h)
}

func resolveCountry(name, host string) (string, string, string, string) {
	combined := strings.ToLower(name + " " + host)
	type cEntry struct {
		code, emoji, fa, en string
		keys                []string
	}
	entries := []cEntry{
		{"DE", "🇩🇪", "آلمان", "Germany", []string{"🇩🇪", "آلمان", "germany", "falkenstein", "hetzner", "frankfurt", "de-", ".de"}},
		{"TR", "🇹🇷", "ترکیه", "Turkey", []string{"🇹🇷", "ترکیه", "turkey", "istanbul", "tr-", ".tr"}},
		{"NL", "🇳🇱", "هلند", "Netherlands", []string{"🇳🇱", "هلند", "netherlands", "amsterdam", "nl-", ".nl"}},
		{"FR", "🇫🇷", "فرانسه", "France", []string{"🇫🇷", "فرانسه", "france", "paris", "fr-", ".fr"}},
		{"GB", "🇬🇧", "انگلیس", "United Kingdom", []string{"🇬🇧", "انگلیس", "بریتانیا", "england", "london", "uk-", "gb-"}},
		{"US", "🇺🇸", "آمریکا", "United States", []string{"🇺🇸", "آمریکا", "امریکا", "usa", "united states", "us-"}},
		{"FI", "🇫🇮", "فنلاند", "Finland", []string{"🇫🇮", "فنلاند", "finland", "helsinki", "fi-"}},
		{"SE", "🇸🇪", "سوئد", "Sweden", []string{"🇸🇪", "سوئد", "sweden", "stockholm", "se-"}},
		{"AE", "🇦🇪", "امارات", "UAE", []string{"🇦🇪", "امارات", "دبی", "dubai", "uae", "ae-"}},
		{"CA", "🇨🇦", "کانادا", "Canada", []string{"🇨🇦", "کانادا", "canada", "toronto", "ca-"}},
		{"SG", "🇸🇬", "سنگاپور", "Singapore", []string{"🇸🇬", "سنگاپور", "singapore", "sg-"}},
		{"JP", "🇯🇵", "ژاپن", "Japan", []string{"🇯🇵", "ژاپن", "japan", "tokyo", "jp-"}},
		{"CH", "🇨🇭", "سوئیس", "Switzerland", []string{"🇨🇭", "سوئیس", "switzerland", "zurich", "ch-"}},
		{"AT", "🇦🇹", "اتریش", "Austria", []string{"🇦🇹", "اتریش", "austria", "vienna", "at-"}},
		{"PL", "🇵🇱", "لهستان", "Poland", []string{"🇵🇱", "لهستان", "poland", "warsaw", "pl-"}},
		{"RU", "🇷🇺", "روسیه", "Russia", []string{"🇷🇺", "روسیه", "russia", "moscow", "ru-"}},
	}
	for _, e := range entries {
		for _, k := range e.keys {
			if strings.Contains(combined, k) {
				return e.code, e.emoji, e.fa, e.en
			}
		}
	}
	return "UN", "🌐", "سرور جهانی", "Global Server"
}

func isInfoNode(host string, port int, uuid string) bool {
	h := strings.ToLower(strings.TrimSpace(host))
	if h == "" || h == "127.0.0.1" || h == "0.0.0.0" || h == "localhost" || h == "::1" || h == "1.1.1.1" || h == "8.8.8.8" || port <= 5 {
		return true
	}
	if uuid == "00000000-0000-0000-0000-000000000000" {
		return true
	}
	return false
}

func buildTransportSummary(proto string, extra map[string]interface{}) string {
	parts := []string{strings.ToUpper(proto)}
	if t, ok := extra["type"].(string); ok && t != "" && strings.ToLower(t) != "tcp" {
		parts = append(parts, strings.ToUpper(t))
	}
	if s, ok := extra["security"].(string); ok && s != "" && strings.ToLower(s) != "none" {
		parts = append(parts, strings.ToUpper(s))
	}
	return strings.Join(parts, " · ")
}

func parseSingleURI(rawLine string) (*ServerProfile, bool) {
	line := strings.TrimSpace(rawLine)
	if line == "" || strings.HasPrefix(line, "#") || strings.HasPrefix(line, "//") {
		return nil, false
	}
	lower := strings.ToLower(line)
	if strings.HasPrefix(lower, "wireguard://") || strings.HasPrefix(lower, "wg://") {
		return parseWireguardURI(line)
	}
	if strings.HasPrefix(lower, "ss://") {
		if profile, ok := parseShadowsocksLegacy(line); ok {
			return profile, true
		}
	}

	// VMess base64 JSON
	if strings.HasPrefix(lower, "vmess://") && !strings.Contains(line, "@") {
		b64 := strings.TrimSpace(line[8:])
		if idx := strings.Index(b64, "#"); idx >= 0 {
			b64 = b64[:idx]
		}
		b64 = strings.ReplaceAll(strings.ReplaceAll(b64, "-", "+"), "_", "/")
		if rem := len(b64) % 4; rem != 0 {
			b64 += strings.Repeat("=", 4-rem)
		}
		decoded, err := base64.StdEncoding.DecodeString(b64)
		if err != nil {
			return nil, false
		}
		var m map[string]interface{}
		if json.Unmarshal(decoded, &m) != nil {
			return nil, false
		}
		host := fmt.Sprintf("%v", m["add"])
		port, _ := strconv.Atoi(fmt.Sprintf("%v", m["port"]))
		if port == 0 {
			port = 443
		}
		uuid := fmt.Sprintf("%v", m["id"])
		ps := strings.TrimSpace(fmt.Sprintf("%v", m["ps"]))
		if ps == "" || ps == "<nil>" {
			ps = host
		}
		netType := fmt.Sprintf("%v", m["net"])
		if netType == "" || netType == "<nil>" {
			netType = "tcp"
		}
		tlsVal := fmt.Sprintf("%v", m["tls"])
		sec := "none"
		if tlsVal == "tls" || tlsVal == "true" {
			sec = "tls"
		}
		extra := map[string]interface{}{
			"uuid":     uuid,
			"type":     netType,
			"security": sec,
			"sni":      fmt.Sprintf("%v", m["sni"]),
			"host":     fmt.Sprintf("%v", m["host"]),
			"path":     fmt.Sprintf("%v", m["path"]),
		}
		cc, emoji, fa, en := resolveCountry(ps, host)
		info := isInfoNode(host, port, uuid)
		return &ServerProfile{
			ID:            "vmess_" + stableHash(line),
			DisplayName:   ps,
			Protocol:      "vmess",
			ServerAddress: host,
			ServerPort:    port,
			CountryCode:   cc,
			FlagEmoji:     emoji,
			CountryFa:     fa,
			CountryEn:     en,
			TransportTag:  buildTransportSummary("vmess", extra),
			IsInfoNode:    info,
			Extra:         extra,
		}, true
	}

	var proto string
	switch {
	case strings.HasPrefix(lower, "vless://"):
		proto = "vless"
	case strings.HasPrefix(lower, "trojan://"):
		proto = "trojan"
	case strings.HasPrefix(lower, "hysteria2://"), strings.HasPrefix(lower, "hy2://"):
		proto = "hysteria2"
	case strings.HasPrefix(lower, "hysteria://"):
		proto = "hysteria"
	case strings.HasPrefix(lower, "tuic://"):
		proto = "tuic"
	case strings.HasPrefix(lower, "anytls://"):
		proto = "anytls"
	case strings.HasPrefix(lower, "ss://"):
		proto = "shadowsocks"
	default:
		return nil, false
	}

	var remark string
	beforeFrag := line
	if hashIdx := strings.Index(line, "#"); hashIdx >= 0 {
		beforeFrag = line[:hashIdx]
		rawFrag := line[hashIdx+1:]
		if unescaped, err := url.QueryUnescape(rawFrag); err == nil {
			remark = strings.TrimSpace(unescaped)
		} else {
			remark = strings.TrimSpace(rawFrag)
		}
	}

	u, err := url.Parse(beforeFrag)
	if err != nil || u.Hostname() == "" {
		return nil, false
	}
	host := u.Hostname()
	port, _ := strconv.Atoi(u.Port())
	if port <= 0 {
		port = 443
	}
	if remark == "" {
		remark = host
	}

	userName := u.User.Username()
	if unescaped, err := url.QueryUnescape(userName); err == nil {
		userName = unescaped
	}
	userPassword, hasUserPassword := u.User.Password()
	if hasUserPassword {
		if unescaped, err := url.QueryUnescape(userPassword); err == nil {
			userPassword = unescaped
		}
	}
	userInfo := userName
	if hasUserPassword {
		userInfo = userName + ":" + userPassword
	}

	q := u.Query()
	extra := map[string]interface{}{}
	for k, vals := range q {
		if len(vals) > 0 {
			extra[k] = vals[0]
		}
	}

	switch proto {
	case "vless":
		extra["uuid"] = userName
	case "trojan":
		extra["password"] = userName
		if _, ok := extra["security"]; !ok {
			extra["security"] = "tls"
		}
	case "hysteria2":
		if userName != "" {
			extra["auth"] = userName
		}
		extra["security"] = "tls"
	case "hysteria":
		if userName != "" {
			extra["auth"] = userName
		}
		if _, ok := extra["sni"]; !ok {
			if peer := q.Get("peer"); peer != "" {
				extra["sni"] = peer
			}
		}
		extra["security"] = "tls"
	case "tuic":
		extra["uuid"] = userName
		if hasUserPassword {
			extra["password"] = userPassword
		}
		if _, ok := extra["sni"]; !ok {
			if peer := q.Get("peer"); peer != "" {
				extra["sni"] = peer
			}
		}
		if _, ok := extra["alpn"]; !ok {
			extra["alpn"] = "h3"
		}
		extra["security"] = "tls"
	case "anytls":
		extra["password"] = userName
		if hasUserPassword && userPassword != "" {
			extra["password"] = userPassword
		}
		if _, ok := extra["sni"]; !ok {
			if peer := q.Get("peer"); peer != "" {
				extra["sni"] = peer
			}
		}
		extra["security"] = "tls"
	case "shadowsocks":
		if hasUserPassword {
			extra["method"] = userName
			extra["password"] = userPassword
		} else {
			decodedUser := userName
			if !strings.Contains(decodedUser, ":") {
				if raw, err := decodeBase64Flexible(decodedUser); err == nil {
					decodedUser = string(raw)
				}
			}
			if colon := strings.Index(decodedUser, ":"); colon > 0 {
				extra["method"] = decodedUser[:colon]
				extra["password"] = decodedUser[colon+1:]
			}
		}
	}
	if _, ok := extra["sni"]; !ok {
		if peer := q.Get("peer"); peer != "" {
			extra["sni"] = peer
		}
	}
	if obfsPassword := q.Get("obfs-password"); obfsPassword != "" {
		extra["obfsPassword"] = obfsPassword
	}

	cc, emoji, fa, en := resolveCountry(remark, host)
	info := isInfoNode(host, port, userInfo)
	return &ServerProfile{
		ID:            proto + "_" + stableHash(line),
		DisplayName:   remark,
		Protocol:      proto,
		ServerAddress: host,
		ServerPort:    port,
		CountryCode:   cc,
		FlagEmoji:     emoji,
		CountryFa:     fa,
		CountryEn:     en,
		TransportTag:  buildTransportSummary(proto, extra),
		IsInfoNode:    info,
		Extra:         extra,
	}, true
}

func parseSubscriptionPayload(payload string) []ServerProfile {
	trimmed := strings.TrimSpace(payload)
	if trimmed == "" {
		return nil
	}
	if profile, ok := parseWireguardINI(trimmed); ok {
		return []ServerProfile{*profile}
	}

	// Try direct multiline first
	lines := strings.Split(strings.ReplaceAll(trimmed, "\r\n", "\n"), "\n")
	var results []ServerProfile
	for _, l := range lines {
		if p, ok := parseSingleURI(l); ok {
			results = append(results, *p)
		}
	}
	if len(results) > 0 {
		return results
	}

	// Try Base64 decoding
	var b64Builder strings.Builder
	for _, l := range lines {
		s := strings.TrimSpace(l)
		if s == "" || strings.HasPrefix(s, "#") || strings.HasPrefix(s, "//") {
			continue
		}
		b64Builder.WriteString(s)
	}
	b64 := strings.ReplaceAll(strings.ReplaceAll(b64Builder.String(), "-", "+"), "_", "/")
	if rem := len(b64) % 4; rem != 0 {
		b64 += strings.Repeat("=", 4-rem)
	}
	if decoded, err := base64.StdEncoding.DecodeString(b64); err == nil {
		decLines := strings.Split(strings.ReplaceAll(string(decoded), "\r\n", "\n"), "\n")
		for _, l := range decLines {
			if p, ok := parseSingleURI(l); ok {
				results = append(results, *p)
			}
		}
	}
	return results
}

func measureSinglePing(p ServerProfile) int {
	if p.IsInfoNode || p.ServerAddress == "" || p.ServerPort <= 0 {
		return -1
	}
	addr := net.JoinHostPort(p.ServerAddress, strconv.Itoa(p.ServerPort))
	start := time.Now()
	conn, err := net.DialTimeout("tcp", addr, 1400*time.Millisecond)
	if err != nil {
		return -1
	}
	_ = conn.Close()
	ms := int(time.Since(start).Milliseconds())
	if ms <= 0 {
		ms = 1
	}
	return ms
}

func pingAllProfilesParallel() map[string]int {
	mu.Lock()
	profiles := append([]ServerProfile(nil), state.Profiles...)
	mu.Unlock()

	results := make(map[string]int)
	var resMu sync.Mutex
	var wg sync.WaitGroup
	sem := make(chan struct{}, 32)

	for _, p := range profiles {
		if p.IsInfoNode {
			continue
		}
		wg.Add(1)
		go func(prof ServerProfile) {
			defer wg.Done()
			sem <- struct{}{}
			ms := measureSinglePing(prof)
			<-sem
			resMu.Lock()
			results[prof.ID] = ms
			resMu.Unlock()
		}(p)
	}
	wg.Wait()

	mu.Lock()
	for k, v := range results {
		state.ProfilePings[k] = v
	}
	if state.IsSmartMode {
		if best := pickBestProfileLocked(); best != nil {
			state.ActiveProfileID = best.ID
		}
	}
	if ping, ok := state.ProfilePings[state.ActiveProfileID]; ok {
		state.LivePingMs = ping
		if ping > 0 {
			state.PingHistory = append(state.PingHistory, ping)
			if len(state.PingHistory) > 16 {
				state.PingHistory = state.PingHistory[len(state.PingHistory)-16:]
			}
		}
	}
	saveStateLocked()
	mu.Unlock()
	return results
}

func pickBestProfileLocked() *ServerProfile {
	var best *ServerProfile
	bestPing := 999999
	for i := range state.Profiles {
		p := &state.Profiles[i]
		if p.IsInfoNode {
			continue
		}
		if best == nil {
			best = p
		}
		if ms, ok := state.ProfilePings[p.ID]; ok && ms > 0 && ms < bestPing {
			bestPing = ms
			best = p
		}
	}
	return best
}

func ensureSingboxBinary() (string, error) {
	exePath, _ := os.Executable()
	exeDir := filepath.Dir(exePath)
	binName := "sing-box.exe"
	if runtime.GOOS != "windows" {
		binName = "sing-box"
	}

	candidates := []string{
		filepath.Join(exeDir, "bin", binName),
		filepath.Join(exeDir, binName),
		filepath.Join(filepath.Dir(storagePath), "bin", binName),
	}
	for _, c := range candidates {
		if info, err := os.Stat(c); err == nil && !info.IsDir() {
			return c, nil
		}
	}

	if runtime.GOOS != "windows" {
		return "", fmt.Errorf("فایل هسته %s یافت نشد؛ دانلود خودکار فقط برای ویندوز فعال است", binName)
	}

	targetDir := filepath.Join(filepath.Dir(storagePath), "bin")
	if err := os.MkdirAll(targetDir, 0755); err != nil {
		return "", err
	}
	targetPath := filepath.Join(targetDir, binName)

	const (
		zipURL       = "https://github.com/SagerNet/sing-box/releases/download/v1.14.4/sing-box-1.14.4-windows-amd64.zip"
		zipSHA256Hex = "99185d75d314a07dbba4a130c8ad986cbeb629a07927975636b341ca61f991df"
	)

	client := &http.Client{Timeout: 120 * time.Second}
	resp, err := client.Get(zipURL)
	if err != nil {
		return "", fmt.Errorf("دانلود خودکار هسته ناموفق بود: %w", err)
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return "", fmt.Errorf("دانلود خودکار هسته ناموفق بود (HTTP %d)", resp.StatusCode)
	}

	body, err := io.ReadAll(io.LimitReader(resp.Body, 128*1024*1024))
	if err != nil {
		return "", err
	}
	digest := sha256.Sum256(body)
	if hex.EncodeToString(digest[:]) != zipSHA256Hex {
		return "", fmt.Errorf("checksum هسته sing-box مطابق نسخه تأییدشده نیست")
	}

	zr, err := zip.NewReader(bytes.NewReader(body), int64(len(body)))
	if err != nil {
		return "", err
	}

	foundExecutable := false
	for _, f := range zr.File {
		name := filepath.Base(f.Name)
		if name == "" || name == "." || name == ".." {
			continue
		}
		mode := os.FileMode(0644)
		if strings.EqualFold(name, binName) {
			mode = 0755
			foundExecutable = true
		}
		rc, err := f.Open()
		if err != nil {
			return "", err
		}
		out, err := os.OpenFile(filepath.Join(targetDir, name), os.O_CREATE|os.O_WRONLY|os.O_TRUNC, mode)
		if err != nil {
			rc.Close()
			return "", err
		}
		_, copyErr := io.Copy(out, rc)
		closeErr := out.Close()
		rc.Close()
		if copyErr != nil {
			return "", copyErr
		}
		if closeErr != nil {
			return "", closeErr
		}
	}
	if !foundExecutable {
		return "", fmt.Errorf("sing-box.exe در بسته دانلودشده یافت نشد")
	}
	return targetPath, nil
}

func queryRegValue(name string) (string, bool) {
	const regKey = `HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings`
	cmd := exec.Command("reg", "query", regKey, "/v", name)
	configureHiddenProcess(cmd)
	out, err := cmd.Output()
	if err != nil {
		return "", false
	}
	for _, line := range strings.Split(string(out), "\n") {
		fields := strings.Fields(line)
		if len(fields) >= 3 && strings.EqualFold(fields[0], name) {
			return strings.Join(fields[2:], " "), true
		}
	}
	return "", false
}

func setRegValue(name, valueType, value string) error {
	const regKey = `HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings`
	cmd := exec.Command("reg", "add", regKey, "/v", name, "/t", valueType, "/d", value, "/f")
	configureHiddenProcess(cmd)
	out, err := cmd.CombinedOutput()
	if err != nil {
		return fmt.Errorf("reg add %s failed: %w (%s)", name, err, strings.TrimSpace(string(out)))
	}
	return nil
}

func deleteRegValue(name string) error {
	const regKey = `HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings`
	cmd := exec.Command("reg", "delete", regKey, "/v", name, "/f")
	configureHiddenProcess(cmd)
	out, err := cmd.CombinedOutput()
	if err != nil {
		return fmt.Errorf("reg delete %s failed: %w (%s)", name, err, strings.TrimSpace(string(out)))
	}
	return nil
}

func restoreRegValue(name, valueType, value string, present bool) error {
	if present {
		return setRegValue(name, valueType, value)
	}
	return deleteRegValue(name)
}

func setWindowsSystemProxy(enable bool, port int) {
	if runtime.GOOS != "windows" {
		return
	}
	proxyMu.Lock()
	defer proxyMu.Unlock()
	if enable {
		if !proxyManaged {
			enableValue, enablePresent := queryRegValue("ProxyEnable")
			serverValue, serverPresent := queryRegValue("ProxyServer")
			autoConfigValue, autoConfigPresent := queryRegValue("AutoConfigURL")
			overrideValue, overridePresent := queryRegValue("ProxyOverride")
			proxySaved = &proxySnapshot{
				enable:            enableValue,
				enablePresent:     enablePresent,
				server:            serverValue,
				serverPresent:     serverPresent,
				autoConfig:        autoConfigValue,
				autoConfigPresent: autoConfigPresent,
				override:          overrideValue,
				overridePresent:   overridePresent,
			}
			proxyManaged = true
		}
		_ = deleteRegValue("AutoConfigURL")
		if err := setRegValue("ProxyServer", "REG_SZ", fmt.Sprintf("127.0.0.1:%d", port)); err != nil {
			fmt.Fprintln(os.Stderr, "system proxy:", err)
			return
		}
		if err := setRegValue("ProxyOverride", "REG_SZ", "localhost;127.*;<local>"); err != nil {
			fmt.Fprintln(os.Stderr, "system proxy:", err)
			return
		}
		if err := setRegValue("ProxyEnable", "REG_DWORD", "1"); err != nil {
			fmt.Fprintln(os.Stderr, "system proxy:", err)
			return
		}
		notifySystemProxyChanged()
		return
	}
	if !proxyManaged {
		return
	}
	proxyManaged = false
	saved := proxySaved
	proxySaved = nil
	if saved == nil {
		_ = setRegValue("ProxyEnable", "REG_DWORD", "0")
		notifySystemProxyChanged()
		return
	}
	_ = restoreRegValue("ProxyEnable", "REG_DWORD", saved.enable, saved.enablePresent)
	_ = restoreRegValue("ProxyServer", "REG_SZ", saved.server, saved.serverPresent)
	_ = restoreRegValue("AutoConfigURL", "REG_SZ", saved.autoConfig, saved.autoConfigPresent)
	_ = restoreRegValue("ProxyOverride", "REG_SZ", saved.override, saved.overridePresent)
	notifySystemProxyChanged()
}

func findFreeLoopbackPort() (int, error) {
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		return 0, err
	}
	defer listener.Close()
	return listener.Addr().(*net.TCPAddr).Port, nil
}

func stopTunnelLocked() {
	tunnelGeneration++
	setWindowsSystemProxy(false, 0)
	if singboxCmd != nil && singboxCmd.Process != nil {
		_ = singboxCmd.Process.Kill()
		singboxCmd = nil
	}
	if activeCfg != "" {
		_ = os.Remove(activeCfg)
		activeCfg = ""
	}
	state.Phase = "disconnected"
	state.ConnectedSinceUnix = 0
	state.Verified = false
	state.LastVerifiedUnix = 0
}

func startTunnelWithActiveProfile() error {
	mu.Lock()
	if state.IsSmartMode {
		if best := pickBestProfileLocked(); best != nil {
			state.ActiveProfileID = best.ID
		}
	}
	var chosen *ServerProfile
	for i := range state.Profiles {
		if state.Profiles[i].ID == state.ActiveProfileID && !state.Profiles[i].IsInfoNode {
			chosen = &state.Profiles[i]
			break
		}
	}
	if chosen == nil {
		chosen = pickBestProfileLocked()
		if chosen != nil {
			state.ActiveProfileID = chosen.ID
		}
	}
	if chosen == nil {
		state.Phase = "failed"
		state.ErrorMessage = "لطفاً ابتدا یک اشتراک یا سرور معتبر اضافه کنید."
		mu.Unlock()
		return errors.New(state.ErrorMessage)
	}
	prof := *chosen
	routing := state.RoutingOptions
	state.Phase = "connecting"
	state.ErrorMessage = ""
	stopTunnelLocked()
	state.Phase = "connecting"
	mu.Unlock()

	listenPort, err := findFreeLoopbackPort()
	if err != nil {
		mu.Lock()
		state.Phase = "failed"
		state.ErrorMessage = "پورت آزاد محلی برای هسته اتصال یافت نشد (ERR-CORE-PORT)."
		mu.Unlock()
		return err
	}
	mu.Lock()
	state.MixedPort = listenPort
	mu.Unlock()

	if routing.UseTunMode && runtime.GOOS == "windows" && !isRunningAsAdministrator() {
		mu.Lock()
		state.Phase = "failed"
		state.ErrorMessage = "برای استفاده از حالت TUN در ویندوز، برنامه را با دسترسی Administrator اجرا کنید (ERR-TUN-ADMIN)."
		mu.Unlock()
		return errors.New("ERR-TUN-ADMIN")
	}
	if err := validateProfileSupport(prof); err != nil {
		mu.Lock()
		state.Phase = "failed"
		state.ErrorMessage = err.Error()
		mu.Unlock()
		return err
	}

	binPath, err := ensureSingboxBinary()
	if err != nil {
		mu.Lock()
		state.Phase = "failed"
		state.ErrorMessage = err.Error()
		mu.Unlock()
		return err
	}

	cfgMap := buildSingboxConfig(prof, routing, listenPort)
	cfgBytes, _ := json.MarshalIndent(cfgMap, "", "  ")
	cfgFile := filepath.Join(os.TempDir(), fmt.Sprintf("speedll_win_%d.json", time.Now().UnixNano()))
	if err := os.WriteFile(cfgFile, cfgBytes, 0600); err != nil {
		mu.Lock()
		state.Phase = "failed"
		state.ErrorMessage = "خطا در ساخت فایل کانفیگ موقت"
		mu.Unlock()
		return err
	}

	cmd := exec.Command(binPath, "run", "-c", cfgFile)
	cmd.Dir = filepath.Dir(binPath)
	configureHiddenProcess(cmd)
	var stderrBuf bytes.Buffer
	cmd.Stderr = &stderrBuf

	if err := cmd.Start(); err != nil {
		_ = os.Remove(cfgFile)
		mu.Lock()
		state.Phase = "failed"
		state.ErrorMessage = "خطا در اجرای هسته sing-box: " + err.Error()
		mu.Unlock()
		return err
	}

	exitCh := make(chan error, 1)
	go func() {
		exitCh <- cmd.Wait()
	}()

	ready := false
	exited := false
	deadline := time.Now().Add(10 * time.Second)
	for time.Now().Before(deadline) {
		select {
		case <-exitCh:
			exited = true
		default:
		}
		if exited {
			break
		}
		conn, dialErr := net.DialTimeout("tcp", fmt.Sprintf("127.0.0.1:%d", listenPort), 200*time.Millisecond)
		if dialErr == nil {
			_ = conn.Close()
			ready = true
			break
		}
		time.Sleep(180 * time.Millisecond)
	}

	if !ready {
		_ = cmd.Process.Kill()
		if !exited {
			<-exitCh
		}
		_ = os.Remove(cfgFile)
		mu.Lock()
		state.Phase = "failed"
		if exited {
			state.ErrorMessage = "هسته sing-box پیش از آماده‌شدن متوقف شد (ERR-CORE-CRASH)."
		} else {
			state.ErrorMessage = "هسته sing-box پورت محلی را باز نکرد (ERR-CORE-PORT-TIMEOUT)."
		}
		mu.Unlock()
		return errors.New(state.ErrorMessage)
	}

	if routing.VerifyConnection {
		proxyAddress := fmt.Sprintf("127.0.0.1:%d", listenPort)
		if verifyErr := verifyTunnelFunc(proxyAddress, routing.VerifyUrl); verifyErr != nil {
			_ = cmd.Process.Kill()
			if !exited {
				<-exitCh
			}
			_ = os.Remove(cfgFile)
			mu.Lock()
			state.Phase = "failed"
			state.Verified = false
			state.LastVerifiedUnix = 0
			state.ErrorMessage = verifyErr.Error()
			mu.Unlock()
			return verifyErr
		}
	}

	if runtime.GOOS == "windows" && !routing.UseTunMode {
		setWindowsSystemProxy(true, listenPort)
	}

	mu.Lock()
	singboxCmd = cmd
	activeCfg = cfgFile
	generation := tunnelGeneration
	state.Phase = "connected"
	state.ConnectedSinceUnix = time.Now().Unix()
	state.ErrorMessage = ""
	if routing.VerifyConnection {
		state.Verified = true
		state.LastVerifiedUnix = time.Now().Unix()
	} else {
		state.Verified = false
		state.LastVerifiedUnix = 0
	}
	mu.Unlock()

	go func() {
		<-exitCh
		mu.Lock()
		defer mu.Unlock()
		if generation != tunnelGeneration || singboxCmd != cmd {
			return
		}
		singboxCmd = nil
		setWindowsSystemProxy(false, 0)
		if activeCfg != "" {
			_ = os.Remove(activeCfg)
			activeCfg = ""
		}
		if state.Phase == "connected" || state.Phase == "connecting" {
			state.Phase = "failed"
			state.ConnectedSinceUnix = 0
			state.Verified = false
			state.LastVerifiedUnix = 0
			state.ErrorMessage = "هسته اتصال به‌طور ناگهانی متوقف شد (ERR-CORE-CRASH)."
		}
	}()

	go func() {
		ms := measureSinglePing(prof)
		mu.Lock()
		state.LivePingMs = ms
		state.ProfilePings[prof.ID] = ms
		mu.Unlock()
	}()

	return nil
}

func isBlockedIP(ip net.IP) bool {
	if ip == nil {
		return true
	}
	if ip.IsLoopback() || ip.IsPrivate() || ip.IsUnspecified() ||
		ip.IsLinkLocalUnicast() || ip.IsLinkLocalMulticast() || ip.IsMulticast() {
		return true
	}
	if ip4 := ip.To4(); ip4 != nil && ip4[0] == 100 && ip4[1] >= 64 && ip4[1] <= 127 {
		return true
	}
	return false
}

func safeSubscriptionDialContext(ctx context.Context, network, address string) (net.Conn, error) {
	host, port, err := net.SplitHostPort(address)
	if err != nil {
		return nil, err
	}
	addresses, err := net.DefaultResolver.LookupIPAddr(ctx, host)
	if err != nil {
		return nil, err
	}
	var lastErr error
	for _, candidate := range addresses {
		if isBlockedIP(candidate.IP) {
			return nil, errors.New("آدرس مقصد اشتراک مجاز نیست")
		}
		dialer := net.Dialer{Timeout: 10 * time.Second}
		conn, dialErr := dialer.DialContext(ctx, network, net.JoinHostPort(candidate.IP.String(), port))
		if dialErr == nil {
			return conn, nil
		}
		lastErr = dialErr
	}
	if lastErr == nil {
		lastErr = errors.New("آدرس اشتراک قابل دسترسی نیست")
	}
	return nil, lastErr
}

func newSubscriptionHTTPClient() *http.Client {
	transport := &http.Transport{
		DialContext:           safeSubscriptionDialContext,
		TLSHandshakeTimeout:   10 * time.Second,
		ResponseHeaderTimeout: 15 * time.Second,
	}
	return &http.Client{
		Timeout:   20 * time.Second,
		Transport: transport,
		CheckRedirect: func(req *http.Request, via []*http.Request) error {
			if len(via) >= 3 {
				return errors.New("تعداد ریدایرکت‌های اشتراک بیش از حد مجاز است")
			}
			if req.URL.Scheme != "http" && req.URL.Scheme != "https" {
				return errors.New("طرح آدرس اشتراک مجاز نیست")
			}
			return nil
		},
	}
}

func openDesktopAppWindow(urlStr string) {
	if runtime.GOOS != "windows" {
		return
	}
	userDataDir := filepath.Join(filepath.Dir(storagePath), "WindowProfile")
	_ = os.MkdirAll(userDataDir, 0755)

	candidates := []string{
		`C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe`,
		`C:\Program Files\Microsoft\Edge\Application\msedge.exe`,
		`C:\Program Files\Google\Chrome\Application\chrome.exe`,
	}
	for _, browser := range candidates {
		if _, err := os.Stat(browser); err == nil {
			cmd := exec.Command(
				browser,
				"--app="+urlStr,
				"--window-size=480,830",
				"--user-data-dir="+userDataDir,
				"--no-first-run",
				"--disable-extensions",
			)
			configureHiddenProcess(cmd)
			if cmd.Start() == nil {
				// Edge/Chrome can hand the URL to an existing process and exit
				// immediately. Keep the local HTTP server alive so the opened
				// tab does not hit ERR_CONNECTION_REFUSED.
				go func() { _ = cmd.Wait() }()
				return
			}
		}
	}
	_ = exec.Command("rundll32", "url.dll,FileProtocolHandler", urlStr).Start()
}

func main() {
	initDefaultState()

	mux := http.NewServeMux()
	mux.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		_, _ = w.Write(embeddedUI)
	})

	mux.HandleFunc("/api/state", func(w http.ResponseWriter, r *http.Request) {
		mu.Lock()
		defer mu.Unlock()
		w.Header().Set("Content-Type", "application/json; charset=utf-8")
		_ = json.NewEncoder(w).Encode(state)
	})

	mux.HandleFunc("/api/toggle", func(w http.ResponseWriter, r *http.Request) {
		mu.Lock()
		curPhase := state.Phase
		mu.Unlock()

		if curPhase == "connected" || curPhase == "connecting" {
			mu.Lock()
			stopTunnelLocked()
			mu.Unlock()
		} else {
			_ = startTunnelWithActiveProfile()
		}
		mu.Lock()
		defer mu.Unlock()
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(state)
	})

	mux.HandleFunc("/api/select", func(w http.ResponseWriter, r *http.Request) {
		var body struct {
			ID        string `json:"id"`
			SmartMode *bool  `json:"smartMode"`
		}
		_ = json.NewDecoder(r.Body).Decode(&body)

		mu.Lock()
		wasConnected := state.Phase == "connected"
		if body.SmartMode != nil {
			state.IsSmartMode = *body.SmartMode
			if state.IsSmartMode {
				if best := pickBestProfileLocked(); best != nil {
					state.ActiveProfileID = best.ID
				}
			}
		}
		if body.ID != "" {
			state.ActiveProfileID = body.ID
			state.IsSmartMode = false
		}
		if p, ok := state.ProfilePings[state.ActiveProfileID]; ok {
			state.LivePingMs = p
		}
		saveStateLocked()
		mu.Unlock()

		if wasConnected {
			_ = startTunnelWithActiveProfile()
		} else {
			go func() {
				mu.Lock()
				var active *ServerProfile
				for i := range state.Profiles {
					if state.Profiles[i].ID == state.ActiveProfileID {
						p := state.Profiles[i]
						active = &p
						break
					}
				}
				mu.Unlock()
				if active != nil {
					ms := measureSinglePing(*active)
					mu.Lock()
					state.LivePingMs = ms
					state.ProfilePings[active.ID] = ms
					mu.Unlock()
				}
			}()
		}

		mu.Lock()
		defer mu.Unlock()
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(state)
	})

	mux.HandleFunc("/api/ping-all", func(w http.ResponseWriter, r *http.Request) {
		wasConnected := false
		prevActive := ""
		mu.Lock()
		wasConnected = state.Phase == "connected"
		prevActive = state.ActiveProfileID
		mu.Unlock()

		pingAllProfilesParallel()

		mu.Lock()
		newActive := state.ActiveProfileID
		isSmart := state.IsSmartMode
		mu.Unlock()

		if wasConnected && isSmart && newActive != "" && newActive != prevActive {
			_ = startTunnelWithActiveProfile()
		}

		mu.Lock()
		defer mu.Unlock()
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(state)
	})

	mux.HandleFunc("/api/import", func(w http.ResponseWriter, r *http.Request) {
		var body struct {
			Input string `json:"input"`
		}
		_ = json.NewDecoder(r.Body).Decode(&body)
		text := strings.TrimSpace(body.Input)

		var imported []ServerProfile
		lower := strings.ToLower(text)
		if !strings.Contains(text, "\n") && (strings.HasPrefix(lower, "https://") || strings.HasPrefix(lower, "http://")) {
			client := newSubscriptionHTTPClient()
			req, err := http.NewRequest("GET", text, nil)
			if err == nil {
				req.Header.Set("User-Agent", "v2rayNG/1.8.23 SpeedllConnect/1.1 (sing-box)")
				resp, err := client.Do(req)
				if err == nil {
					rawBytes, _ := io.ReadAll(io.LimitReader(resp.Body, 2*1024*1024))
					headers := resp.Header.Clone()
					resp.Body.Close()
					if resp.StatusCode == 200 {
						imported = parseSubscriptionPayload(string(rawBytes))
					}
					if len(imported) > 0 {
						u, _ := url.Parse(text)
						hostName := "اشتراک"
						if u != nil && u.Host != "" {
							hostName = u.Host
						}
						subID := "sub_" + stableHash(text)
						subscription := SubscriptionSource{
							ID:                subID,
							Name:              hostName,
							URL:               text,
							LastStatusMessage: fmt.Sprintf("دریافت موفق (%d سرور)", len(imported)),
						}
						applySubscriptionHeaders(&subscription, headers)
						if subscription.SubscriberName != "" {
							subscription.Name = subscription.SubscriberName
						}
						for i := range imported {
							if imported[i].Extra == nil {
								imported[i].Extra = map[string]interface{}{}
							}
							imported[i].Extra["subscriptionId"] = subID
						}
						mu.Lock()
						found := false
						for i := range state.Subscriptions {
							if state.Subscriptions[i].ID == subID || state.Subscriptions[i].URL == text {
								state.Subscriptions[i].LastStatusMessage = subscription.LastStatusMessage
								state.Subscriptions[i].UploadBytes = subscription.UploadBytes
								state.Subscriptions[i].DownloadBytes = subscription.DownloadBytes
								state.Subscriptions[i].TotalBytes = subscription.TotalBytes
								state.Subscriptions[i].ExpireUnix = subscription.ExpireUnix
								if subscription.SubscriberName != "" {
									state.Subscriptions[i].SubscriberName = subscription.SubscriberName
									state.Subscriptions[i].Name = subscription.Name
								}
								found = true
								break
							}
						}
						if !found {
							state.Subscriptions = append(state.Subscriptions, subscription)
						}
						mu.Unlock()
					}
				}
			}
		} else {
			imported = parseSubscriptionPayload(text)
		}

		if len(imported) == 0 {
			w.WriteHeader(http.StatusBadRequest)
			w.Header().Set("Content-Type", "application/json")
			_ = json.NewEncoder(w).Encode(map[string]string{
				"error": "خطا در دریافت یا پارس کردن لینک اشتراک / کانفیگ.",
			})
			return
		}

		mu.Lock()
		existingByID := make(map[string]int)
		for i, p := range state.Profiles {
			existingByID[p.ID] = i
		}
		for _, p := range imported {
			if idx, ok := existingByID[p.ID]; ok {
				state.Profiles[idx] = p
			} else {
				state.Profiles = append(state.Profiles, p)
			}
		}
		if state.ActiveProfileID == "" {
			if best := pickBestProfileLocked(); best != nil {
				state.ActiveProfileID = best.ID
			}
		}
		saveStateLocked()
		mu.Unlock()

		go pingAllProfilesParallel()

		mu.Lock()
		defer mu.Unlock()
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(state)
	})

	mux.HandleFunc("/api/refresh-subs", func(w http.ResponseWriter, r *http.Request) {
		mu.Lock()
		subs := append([]SubscriptionSource(nil), state.Subscriptions...)
		mu.Unlock()

		client := newSubscriptionHTTPClient()
		for _, s := range subs {
			req, err := http.NewRequest("GET", s.URL, nil)
			if err != nil {
				continue
			}
			req.Header.Set("User-Agent", "v2rayNG/1.8.23 SpeedllConnect/1.1 (sing-box)")
			resp, err := client.Do(req)
			if err != nil {
				continue
			}
			rawBytes, _ := io.ReadAll(io.LimitReader(resp.Body, 2*1024*1024))
			headers := resp.Header.Clone()
			resp.Body.Close()
			if resp.StatusCode != 200 {
				continue
			}
			imported := parseSubscriptionPayload(string(rawBytes))
			if len(imported) == 0 {
				continue
			}
			updatedSubscription := s
			applySubscriptionHeaders(&updatedSubscription, headers)
			if updatedSubscription.SubscriberName != "" {
				updatedSubscription.Name = updatedSubscription.SubscriberName
			}
			updatedSubscription.LastStatusMessage = fmt.Sprintf("به‌روزرسانی موفق (%d سرور)", len(imported))
			for i := range imported {
				if imported[i].Extra == nil {
					imported[i].Extra = map[string]interface{}{}
				}
				imported[i].Extra["subscriptionId"] = s.ID
			}
			mu.Lock()
			for i := range state.Subscriptions {
				if state.Subscriptions[i].ID == s.ID {
					state.Subscriptions[i] = updatedSubscription
					break
				}
			}
			existingByID := make(map[string]int)
			for i, p := range state.Profiles {
				existingByID[p.ID] = i
			}
			for _, p := range imported {
				if idx, ok := existingByID[p.ID]; ok {
					state.Profiles[idx] = p
				} else {
					state.Profiles = append(state.Profiles, p)
				}
			}
			saveStateLocked()
			mu.Unlock()
		}
		go pingAllProfilesParallel()

		mu.Lock()
		defer mu.Unlock()
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(state)
	})

	mux.HandleFunc("/api/settings", func(w http.ResponseWriter, r *http.Request) {
		var body struct {
			Language           string          `json:"language"`
			ThemePreset        string          `json:"themePreset"`
			RoutingOptions     *RoutingOptions `json:"routingOptions"`
			ClearProfiles      bool            `json:"clearProfiles"`
			DeleteProfile      string          `json:"deleteProfile"`
			DeleteSubscription string          `json:"deleteSubscription"`
			ResetSettings      bool            `json:"resetSettings"`
		}
		_ = json.NewDecoder(r.Body).Decode(&body)

		mu.Lock()
		if body.Language != "" {
			state.Language = body.Language
		}
		if body.ThemePreset != "" {
			state.ThemePreset = body.ThemePreset
		}
		if body.ResetSettings {
			state.RoutingOptions = defaultRoutingOptions()
			state.Language = "fa"
			state.ThemePreset = "royalPurple"
			state.IsSmartMode = false
		}
		if body.RoutingOptions != nil {
			options := *body.RoutingOptions
			if options.RemoteDnsServer == "" {
				options.RemoteDnsServer = "1.1.1.1"
			}
			if options.DirectDnsServer == "" {
				options.DirectDnsServer = "8.8.8.8"
			}
			if options.VerifyUrl == "" {
				options.VerifyUrl = defaultVerifyURL
			}
			state.RoutingOptions = options
		}
		if body.ClearProfiles {
			state.Profiles = []ServerProfile{}
			state.ActiveProfileID = ""
			state.ProfilePings = make(map[string]int)
		}
		if body.DeleteSubscription != "" {
			filteredSubs := make([]SubscriptionSource, 0, len(state.Subscriptions))
			for _, subscription := range state.Subscriptions {
				if subscription.ID != body.DeleteSubscription {
					filteredSubs = append(filteredSubs, subscription)
				}
			}
			state.Subscriptions = filteredSubs
			filteredProfiles := make([]ServerProfile, 0, len(state.Profiles))
			for _, profile := range state.Profiles {
				subID, _ := profile.Extra["subscriptionId"].(string)
				if subID != body.DeleteSubscription {
					filteredProfiles = append(filteredProfiles, profile)
				}
			}
			state.Profiles = filteredProfiles
			if state.ActiveProfileID != "" {
				found := false
				for _, profile := range state.Profiles {
					if profile.ID == state.ActiveProfileID {
						found = true
						break
					}
				}
				if !found {
					if best := pickBestProfileLocked(); best != nil {
						state.ActiveProfileID = best.ID
					} else {
						state.ActiveProfileID = ""
					}
				}
			}
		}
		if body.DeleteProfile != "" {
			filtered := make([]ServerProfile, 0, len(state.Profiles))
			for _, p := range state.Profiles {
				if p.ID != body.DeleteProfile {
					filtered = append(filtered, p)
				}
			}
			state.Profiles = filtered
			if state.ActiveProfileID == body.DeleteProfile {
				if best := pickBestProfileLocked(); best != nil {
					state.ActiveProfileID = best.ID
				} else {
					state.ActiveProfileID = ""
				}
			}
		}
		saveStateLocked()
		defer mu.Unlock()
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(state)
	})

	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		return
	}
	port := listener.Addr().(*net.TCPAddr).Port
	localURL := fmt.Sprintf("http://127.0.0.1:%d", port)

	server := &http.Server{
		Handler:           mux,
		ReadHeaderTimeout: 5 * time.Second,
	}
	go openDesktopAppWindow(localURL)
	_ = server.Serve(listener)
}
