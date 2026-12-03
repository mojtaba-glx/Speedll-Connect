# Windows

مسیر بررسی: TUN adapter، Windows service، elevation، driver dependency، firewall interaction، installer و code signing. راهکار دقیق بعد از POC Engine انتخاب شود.

## وضعیت پیاده‌سازی ۱.۱۳.۱

- [x] تولید کانفیگ sing-box 1.14 برای VLESS/VMess/Trojan/Shadowsocks/Hysteria2/Hysteria/TUIC/AnyTLS/WireGuard
- [x] TUN با آرایه `address`، بررسی Administrator و خطای `ERR-TUN-ADMIN`
- [x] پروکسی سیستم (mixed inbound) و تأیید عبور ترافیک (`ERR-TUNNEL-VERIFY`)
- [x] ذخیره‌سازی state با DPAPI و مهاجرت state قدیمی
- [x] خواندن `Subscription-Userinfo`/`Profile-Title` و نمایش مصرف/انقضا
- [x] بسته‌بندی Go host + sing-box v1.14.4 + Wintun 0.14.1 با checksum
- [x] اسکریپت Installer با Inno Setup 6 (نصب در Program Files، آیکون، شورتکات، حذف‌کننده)
- [x] بومی‌سازی UI هاست برای فارسی/انگلیسی/روسی/چینی
- [ ] اجرای واقعی TUN و route cleanup روی Windows 10/11
- [ ] service install/uninstall
- [ ] least privilege و admin prompts در سناریوهای واقعی
- [ ] firewall و sleep/resume tests
- [ ] اجرای واقعی Installer و تست نصب/حذف روی Windows
- [ ] signing و secure updater

## بیلد

روی ویندوز:

```powershell
pwsh scripts/build_windows.ps1
```

خروجی: `Speedll-Connect-Windows-v1.13.1/`، ZIP همراه `SHA256SUMS.txt` و در صورت نصب Inno Setup، فایل `dist/Speedll-Connect-Setup-v1.13.1.exe`.

در Linux فقط هاست Go قابل cross-compile است:

```bash
cd platform/windows/host
GOOS=windows GOARCH=amd64 go build -trimpath -ldflags "-s -w" -o SpeedllConnectHost.exe .
```
