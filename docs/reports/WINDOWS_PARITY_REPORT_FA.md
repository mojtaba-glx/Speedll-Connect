# گزارش برابری ویندوز — نسخه ۱.۱۳.۱

تاریخ: ۲۰۲۶-۱۲-۰۳  
دامنه: هاست Go ویندوز، آداپتور موتور ویندوز در Flutter، مبدل/پارسر مشترک، UI تنظیمات دسکتاپ، بسته‌بندی و CI.

## خلاصه اجرایی

در این مرحله دو ناسازگاری بحرانی با `sing-box v1.14.4` پیدا و اصلاح شد که پیش از آن باعث می‌شد هاست ویندوز و آداپتور Flutter هیچ کانفیگ معتبری نسازند. سپس تولید کانفیگ هاست Go برای همه پروتکل‌های پشتیبانی‌شده، تأیید عبور ترافیک، رمزنگاری state با DPAPI، فراداده اشتراک و کنترل‌های UI تکمیل شد. تست‌های Go با `sing-box check`، تست‌های Flutter و Dart همگی پاس شدند. با این حال **هیچ اجرای واقعی روی ویندوز، TUN، پروکسی سیستم یا DPAPI انجام نشده است** و باید روی یک میزبان ویندوزی اعتبارسنجی شود.

## یافته‌های بحرانی

1. **فرمت قدیمی DNS در هاست Go**
   - خطا: `legacy DNS server formats are deprecated in sing-box 1.12.0 and removed in sing-box 1.14.0`
   - علت: استفاده از فرمت‌های قدیمی DNS و outboundهای `block`/`dns`.
   - اصلاح: DNS servers با `type: tcp/udp/local`، اکشن‌های `sniff` و `hijack-dns`، حذف outboundهای قدیمی و افزودن `default_domain_resolver`.

2. **فیلدهای حذف‌شده TUN در آداپتور Flutter ویندوز**
   - خطا: `legacy tun address fields are deprecated in sing-box 1.10.0 and removed in sing-box 1.12.0`
   - علت: استفاده از `inet4_address`/`inet6_address`.
   - اصلاح: آرایه `address` با IPv4 و IPv6 شرطی.

3. **خطاهای تکمیلی کانفیگ**
   - Hysteria2 با پورت تک: `bad port range: 443` → نرمال‌سازی به `443:443` در Go و Dart.
   - TUIC با `udp_over_stream` و `udp_relay_mode`: تداخل → حذف `udp_relay_mode` هنگام فعال بودن stream.

## تغییرات پیاده‌سازی‌شده

### هاست Go (`platform/windows/host`)

- تولید کانفیگ جدید sing-box 1.14 در `singbox_config.go` برای:
  `VLESS` (TLS/Reality/Vision)، `VMess`، `Trojan`، `Shadowsocks`، `Hysteria2`، `Hysteria`، `TUIC`، `AnyTLS` و `WireGuard` (به‌صورت endpoint).
- پشتیبانی از mux، IPv6 strategy، قوانین مستقیم سفارشی، DNS راه دور/مستقیم و TUN با `address`.
- `verify.go`: تأیید عبور ترافیک از inbound محلی با هدف پیش‌فرض `http://www.gstatic.com/generate_204`؛ در خطا `ERR-TUNNEL-VERIFY` و عدم اعلام connected.
- `admin_windows.go`: بررسی دسترسی Administrator و خطای `ERR-TUN-ADMIN` برای TUN.
- `state_crypto.go` / `state_crypto_windows.go` / `state_crypto_other.go`: رمزنگاری state با DPAPI و فرمت `SPWSTATE1`؛ مهاجرت state قدیمی.
- `parsers_extra.go`: پارسرهای TUIC، AnyTLS، Hysteria، WireGuard URI/INI و Shadowsocks legacy.
- `subscription_meta.go`: خواندن `Subscription-Userinfo` و `Profile-Title`، ذخیره حجم/انقضا/نام مشترک و اتصال پروفایل‌ها به شناسه اشتراک.
- API تنظیمات: حذف اشتراک به‌همراه پروفایل‌های آن، بازنشانی تنظیمات با حفظ پروفایل‌ها، و اعتبارسنجی مقادیر پیش‌فرض.
- UI: نمایش وضعیت تأیید اتصال، کنترل TUN/IPv6/تأیید اتصال، قوانین مستقیم سفارشی، اطلاعات مصرف/انقضای اشتراک، فهرست و حذف اشتراک‌ها و بازنشانی تنظیمات.
- نسخه هاست و UI به `1.13.1 (Build 22)` به‌روزرسانی شد.
- رفع باگ System Proxy در هاست Go و آداپتور Flutter: فراخوانی `InternetSetOptionW` برای تازه‌سازی تنظیمات WinINET، تنظیم `ProxyOverride` و بازگردانی مقادیر قبلی.
- رد صریح ترنسپورت `xhttp`/`splithttp` با `ERR-XHTTP-UNSUPPORTED` در هاست Go و `ProfileValidator` دارت.
- تکمیل بومی‌سازی UI هاست برای فارسی، انگلیسی، روسی و چینی.

### Flutter (ویندوز/دسکتاپ)

- آداپتور ویندوز: TUN با آرایه `address`، حذف فیلدهای sniff قدیمی، تأیید تونل قبل از connected، خطای `ERR-TUNNEL-VERIFY`، و پشتیبانی از `setUseTunAdapter`.
- تنظیمات دسکتاپ: کلید ذخیره TUN، Provider مربوطه، tile تنظیمات با راهنمای اتصال مجدد، بازگرداندن IPv6، و محدود کردن tileهای اندرویدی/اسکن QR به اندروید یا محیط تست.
- به‌روزرسانی اپ: انتخاب asset ویندوز (`.exe` سپس ZIP) روی ویندوز و APK در سایر پلتفرم‌ها.
- `DiagnosticErrorMapper`: پیام فارسی `ERR-TUNNEL-VERIFY`.

### بسته‌بندی و CI

- `scripts/build_windows.ps1`: ساخت GUI فلاتر و هاست Go، دانلود و تأیید checksumهای sing-box و Wintun، قرار دادن `wintun.dll` کنار هسته، تولید `SHA256SUMS.txt` و ZIP.
- `.github/workflows/build-windows.yml`: بسته‌بندی نسخه `1.13.1` با هاست Go و Wintun.
- `installer/SpeedllConnect.iss`: اسکریپت Inno Setup 6 برای نصب در Program Files، شورتکات‌ها (شامل شورتکات اجرای TUN با UAC)، حذف‌کننده و قرار دادن `sing-box.exe`/`libcronet.dll`/`wintun.dll` در `bin`.
- `.github/workflows/go-host-checks.yml`: اجرای `gofmt`، `go vet`، تست‌های Go با sing-box و cross-build ویندوز amd64/arm64.

## نتایج تست

| بررسی | نتیجه |
|---|---|
| `gofmt -l .` در هاست Go | پاس (بدون خروجی) |
| `go vet ./...` | پاس |
| `SINGBOX_BIN=... go test ./... -count=1` | پاس؛ شامل `sing-box check` برای ۱۰ پروفایل × ۲ حالت مسیریابی و تست‌های verify/state crypto/فراداده اشتراک |
| `GOOS=windows GOARCH=amd64 go build` | پاس |
| `GOOS=windows GOARCH=arm64 go build` | پاس |
| `flutter analyze` | پاس (`No issues found!`) |
| `flutter test` | پاس؛ ۴۷ تست |
| `dart analyze` در `packages/speedll_subscription` | پاس |
| `dart test` در `packages/speedll_subscription` | پاس؛ ۶۷ تست |
| پارس JavaScript و یکتایی IDهای `ui.html` | پاس |

## خروجی بسته محلی

به دلیل نبود میزبان ویندوز، فقط بسته «هاست Go» ساخته شد (بدون GUI فلاتر):

- مسیر: `release-test/windows-host-v1.13.1/`
- ZIP: `release-test/Speedll-Connect-Windows-Host-v1.13.1.zip`
- SHA-256 فایل ZIP: `28d00dbe88a95560bcb7f4938f33b7a126d36a6ed665a065bb228434bb588dab`
- SHA-256 هاست: `b29e8381c2ed5c6b59cf0e0aa8e22ec3ad4280f22af6243ef643cb656235fdf7`
- محتویات: `SpeedllConnectHost.exe`، `bin/sing-box.exe`، `bin/libcronet.dll`، `bin/wintun.dll`، مجوزها، `README-WINDOWS.txt` و `SHA256SUMS.txt`.
- checksumهای ورودی: sing-box zip `99185d75...f991df` و Wintun zip `07c25618...f24ef51` (هر دو مطابق مقادیر رسمی pin شده).

## تأیید نشده / محدودیت‌ها

- `flutter build windows` روی Linux ممکن نیست؛ GUI ویندوز فلاتر در این بسته نیست.
- فایل Installer در این محیط ساخته نشده و باید با `scripts/build_windows.ps1` یا CI ویندوز تولید و تست نصب/حذف شود.
- اجرای واقعی `SpeedllConnectHost.exe`، TUN، `wintun.dll`، پروکسی سیستم ویندوز، DPAPI و اتصال end-to-end روی ویندوز تست نشده است.
- هیچ سرور واقعی یا اشتراک زنده استفاده نشده؛ تست‌ها فقط با fixtureهای sanitized و `sing-box check` هستند.
- Clash YAML و sing-box JSON در هاست Go هنوز پارس نمی‌شوند (در بسته Dart پشتیبانی می‌شوند).
- باینری‌های بسته امضا نشده‌اند؛ SmartScreen ممکن است هشدار دهد.
- در آخرین اجرای محلی، `SINGBOX_BIN` در دسترس نبود و تست‌های وابسته به sing-box skip شدند؛ نتیجه `sing-box check` از اجرای قبلی است و باید در CI تکرار شود.

## گام بعدی پیشنهادی

1. اجرای `scripts/build_windows.ps1` روی Windows 10/11 با Flutter و Go.
2. تست دستی: اتصال system proxy، اتصال TUN با Administrator، خطای `ERR-TUN-ADMIN` بدون elevation، بازیابی state پس از restart، و تأیید `ERR-TUNNEL-VERIFY` با شبکه مسدود.
3. اجرای تست‌های Flutter/Go روی CI ویندوز و ثبت نتایج واقعی.
4. افزودن امضای کد و installer در صورت انتشار عمومی.
