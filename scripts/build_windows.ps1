# Speedll Connect — Windows Desktop Build & Packaging Script (PowerShell)
# Builds SpeedllConnect.exe (Flutter Windows Release), the Go desktop host, and
# bundles sing-box.exe v1.14.4 plus the pinned Wintun driver.

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = Split-Path -Parent $ScriptDir
$AppDir = Join-Path $RepoRoot "app"
$ReleaseDir = Join-Path $AppDir "build\windows\x64\runner\Release"
$BundleVersion = "1.13.1"
$BundleName = "Speedll-Connect-Windows-v$BundleVersion"
$OutputBundleDir = Join-Path $RepoRoot $BundleName
$BinDir = Join-Path $OutputBundleDir "bin"

$SingboxZipUrl = "https://github.com/SagerNet/sing-box/releases/download/v1.14.4/sing-box-1.14.4-windows-amd64.zip"
$SingboxSha256 = "99185d75d314a07dbba4a130c8ad986cbeb629a07927975636b341ca61f991df"
$WintunZipUrl = "https://www.wintun.net/builds/wintun-0.14.1.zip"
$WintunSha256 = "07c256185d6ee3652e09fa55c0b673e2624b565e02c4b9091c79ca7d2f24ef51"

function Assert-Sha256 {
    param([string]$Path, [string]$Expected)
    $actual = (Get-FileHash -Algorithm SHA256 -Path $Path).Hash.ToLowerInvariant()
    if ($actual -ne $Expected) {
        throw "Checksum mismatch for $Path: $actual (expected $Expected)"
    }
}

Write-Host "==> [1/7] Checking Flutter Windows toolchain..." -ForegroundColor Cyan
Set-Location $AppDir
flutter config --enable-windows-desktop
flutter pub get

Write-Host "==> [2/7] Building Speedll Connect Windows Release (.exe)..." -ForegroundColor Cyan
flutter build windows --release

Write-Host "==> [3/7] Building the Go Windows host..." -ForegroundColor Cyan
Push-Location (Join-Path $RepoRoot "platform\windows\host")
try {
    $env:CGO_ENABLED = "0"
    go build -trimpath -ldflags "-s -w" -o (Join-Path $RepoRoot "SpeedllConnectHost.exe") .
} finally {
    Pop-Location
}

Write-Host "==> [4/7] Preparing standalone Windows bundle..." -ForegroundColor Cyan
if (Test-Path $OutputBundleDir) {
    Remove-Item -Recurse -Force $OutputBundleDir
}
New-Item -ItemType Directory -Path $OutputBundleDir | Out-Null
New-Item -ItemType Directory -Path $BinDir -Force | Out-Null
Copy-Item -Path "$ReleaseDir\*" -Destination $OutputBundleDir -Recurse -Force
Copy-Item -Path (Join-Path $RepoRoot "SpeedllConnectHost.exe") -Destination $OutputBundleDir -Force

$TempDir = Join-Path $env:TEMP "speedll-windows-bundle"
if (Test-Path $TempDir) {
    Remove-Item -Recurse -Force $TempDir
}
New-Item -ItemType Directory -Path $TempDir -Force | Out-Null

Write-Host "==> [5/7] Downloading and verifying sing-box + Wintun..." -ForegroundColor Cyan
$SingboxZip = Join-Path $TempDir "sing-box-win.zip"
Invoke-WebRequest -Uri $SingboxZipUrl -OutFile $SingboxZip
Assert-Sha256 -Path $SingboxZip -Expected $SingboxSha256
Expand-Archive -Path $SingboxZip -DestinationPath (Join-Path $TempDir "sing-box") -Force
$SingboxDir = (Get-ChildItem -Path (Join-Path $TempDir "sing-box") -Filter "sing-box.exe" -Recurse | Select-Object -First 1).Directory.FullName
Copy-Item -Path "$SingboxDir\*" -Destination $BinDir -Recurse -Force

$WintunZip = Join-Path $TempDir "wintun.zip"
Invoke-WebRequest -Uri $WintunZipUrl -OutFile $WintunZip
Assert-Sha256 -Path $WintunZip -Expected $WintunSha256
Expand-Archive -Path $WintunZip -DestinationPath (Join-Path $TempDir "wintun") -Force
Copy-Item -Path (Join-Path $TempDir "wintun\wintun\bin\amd64\wintun.dll") -Destination $BinDir -Force
Copy-Item -Path (Join-Path $TempDir "wintun\wintun\LICENSE.txt") -Destination (Join-Path $BinDir "WINTUN-LICENSE.txt") -Force

$Readme = @"
Speedll Connect for Windows v$BundleVersion
==========================================

Contents
--------
SpeedllConnect.exe       Flutter desktop application.
SpeedllConnectHost.exe   Go desktop host (browser-based UI, no Flutter required).
bin\sing-box.exe         sing-box v1.14.4 core.
bin\libcronet.dll        sing-box Windows runtime dependency.
bin\wintun.dll           Wintun 0.14.1 driver for TUN mode.

Run
---
- System proxy mode: run SpeedllConnect.exe (or SpeedllConnectHost.exe) normally.
- TUN mode: right-click the app and choose "Run as administrator".
  Without elevation the app reports ERR-TUN-ADMIN and does not start the tunnel.
- The Go host opens its local UI in the default browser.

Verification
------------
sing-box archive SHA-256: $SingboxSha256
Wintun archive SHA-256:  $WintunSha256

Notes
-----
- This bundle was assembled by scripts/build_windows.ps1.
- Code signing is not included; Windows SmartScreen may warn on first run.
- Real VPN/TUN behavior must be validated on a Windows host.
"@
Set-Content -Path (Join-Path $OutputBundleDir "README-WINDOWS.txt") -Value $Readme -Encoding UTF8

Get-ChildItem -Path $OutputBundleDir -Recurse -File |
    ForEach-Object {
        $relative = $_.FullName.Substring($OutputBundleDir.Length + 1).Replace('\', '/')
        $hash = (Get-FileHash -Algorithm SHA256 -Path $_.FullName).Hash.ToLowerInvariant()
        "$hash  $relative"
    } | Set-Content -Path (Join-Path $OutputBundleDir "SHA256SUMS.txt") -Encoding ASCII

Write-Host "==> [6/7] Creating portable ZIP..." -ForegroundColor Cyan
$ZipPath = Join-Path $RepoRoot "$BundleName.zip"
if (Test-Path $ZipPath) {
    Remove-Item -Force $ZipPath
}
Compress-Archive -Path (Join-Path $OutputBundleDir "*") -DestinationPath $ZipPath -CompressionLevel Optimal

Write-Host "==> [7/7] Building Inno Setup installer (if available)..." -ForegroundColor Cyan
$IsccCandidates = @(
    (Join-Path ${env:ProgramFiles(x86)} "Inno Setup 6\ISCC.exe"),
    (Join-Path $env:ProgramFiles "Inno Setup 6\ISCC.exe")
)
$Iscc = $IsccCandidates | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
if (-not $Iscc) {
    $IsccCommand = Get-Command ISCC.exe -ErrorAction SilentlyContinue
    if ($IsccCommand) { $Iscc = $IsccCommand.Source }
}
if ($Iscc) {
    New-Item -ItemType Directory -Path (Join-Path $RepoRoot "dist") -Force | Out-Null
    & $Iscc (Join-Path $RepoRoot "installer\SpeedllConnect.iss")
    if ($LASTEXITCODE -ne 0) { throw "Inno Setup failed with exit code $LASTEXITCODE" }
    Write-Host "==> Installer: $(Join-Path $RepoRoot "dist\Speedll-Connect-Setup-v$BundleVersion.exe")" -ForegroundColor Green
} else {
    Write-Warning "Inno Setup 6 (ISCC.exe) was not found; portable ZIP was built but the installer was skipped."
}

Write-Host "==> Done! Bundle: $OutputBundleDir" -ForegroundColor Green
Write-Host "==> ZIP: $ZipPath" -ForegroundColor Green
