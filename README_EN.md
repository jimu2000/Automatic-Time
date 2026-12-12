# 🕐 Automatic Windows Time / Timezone / Region Sync

[中文](README.md) | English

Double-click to run: automatically syncs your Windows timezone and region from your IP location. No manual timezone lookup, no commands to remember.

![Screenshot](https://github.com/user-attachments/assets/83362426-a071-4d88-89f2-7e9e8ff1420f)

## ✨ Features

| Feature | Description |
|---------|-------------|
| **Double-click to run** | No install, no setup — just double-click `sync-time-by-ip.bat` |
| **Auto admin elevation** | Automatically triggers the UAC prompt; changing timezone/region needs admin rights and the script handles it |
| **IP-based geolocation** | Calls ipwho.is and other HTTPS services via PowerShell (multi-source fallback) to locate your current IP |
| **Public IP display** | Shows your public IPv4 and IPv6 addresses |
| **Location display** | Shows country, region, and city, in Chinese and English |
| **IANA timezone display** | Shows the IANA timezone for your IP (e.g. Asia/Shanghai) |
| **Auto timezone setting** | Sets the Windows system timezone from the lookup result |
| **Auto region setting** | Sets the Windows region (GeoID) from the lookup result |
| **UTF-8, no garbled text** | Full UTF-8 encoding so Chinese displays correctly |
| **No flash-close** | Smart anchor keeps the result window open instead of vanishing |
| **Bilingual display** | Key information shown in both Chinese and English |

## 🏗️ How It Works

```mermaid
flowchart TD
    A[Double-click sync-time-by-ip.bat] --> B{Already admin?}
    B -->|No| C[Show UAC elevation prompt]
    C --> B
    B -->|Yes| D[PowerShell calls HTTPS geolocation]
    D --> E[Get IP geolocation]
    E --> F[Show public IPv4 / IPv6]
    F --> G[Show country / region / city]
    G --> H[Show IANA timezone]
    H --> I[Set Windows timezone]
    I --> J[Set Windows region GeoID]
    J --> K[Show results<br>window stays open]
```

## 🚀 Quick Start

### Requirements

- Windows 10 / Windows 11
- Internet access (to query HTTPS geolocation services)
- Administrator rights (the script requests UAC elevation automatically)

### Usage

1. Download `sync-time-by-ip.bat` (or clone this repo)
2. Double-click to run
3. Click "Yes" on the UAC prompt
4. Wait for the location results and automatic setup to finish

```bash
# Clone the repo
git clone https://github.com/jimu2000/Automatic-Time.git
```

## 📁 Files

| File | Description |
|------|-------------|
| `sync-time-by-ip.bat` | Main script: elevation, IP lookup, info display, timezone & region setup |

## ❓ FAQ

**Q: It asks for UAC. Can I run it without admin rights?**
A: No. Changing the Windows timezone and region requires administrator rights. The script requests them automatically — just click "Yes".

**Q: The location is wrong. What gives?**
A: Location comes from IP databases such as ipwho.is. If you're behind a proxy or VPN, it shows the proxy exit's location, not your real one — that's expected.

**Q: The window flashes and disappears before I can read it?**
A: The script has a built-in anchor that keeps the result window open. If it still closes instantly, your antivirus may be blocking it — whitelist the script and try again.

**Q: Do I need to reboot after the timezone changes?**
A: No, it takes effect immediately — the taskbar clock updates to the new timezone right away.

## 📄 License

MIT License — use it however you like.

## ⚠️ Limitations, privacy and rollback

- Geolocation uses HTTPS free endpoints ipwho.is → ipapi.co → ipinfo.io in order (ip-api.com's free endpoint does not support HTTPS, so it is not used); providers see your public IP and request time.
- Behind a VPN/proxy you get the exit location; city-level results can be wrong and large multi-timezone countries may match the wrong zone.
- Preview only: `sync-time-by-ip.bat -DryRun` shows the lookup and backs up the current timezone without changing timezone, region or clock.
- Rollback: the previous timezone is saved to `%TEMP%\Automatic-Time-backup.txt`; restore with `tzutil /s "<previous zone>"`.
- Clock calibration uses the HTTPS Date header (second precision) and skips changes ≤2s; use Windows Time / NTP for precise sync.
- This project supersedes the former `-ip-` concept repo, which now only redirects here.
