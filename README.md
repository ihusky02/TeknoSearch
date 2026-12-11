# TeknoSearch

<p align="center">
  <img src="assets/icon.svg" width="112" height="112" alt="TeknoSearch Icon" />
</p>

**TeknoSearch** is a high-security, hardware-accelerated **Chromium** (`QtWebEngine 5.15`) web browser built natively for **Ubuntu Touch 24.04-2.x** (`arm64`), tuned for modern HiDPI OLED smartphones (such as Fairphone 5 with Qualcomm Adreno / Halium 13 EGL/GLES) and verified with OpenStore `click-review` (`pass`).

## Features
- **Chromium Engine (`QtWebEngine 5.15`):** Fast Blink + V8 rendering with hardware GPU rasterization, zero-copy compositing, smooth scrolling, and accelerated video decoding.
- **Google as Default Search Engine:** Smart Omnibox with live Google Suggest autocomplete combined with local Bookmarks and History.
- **Chrome-style Touch Experience:**
  - Multi-tab manager with visual tab switcher and tab counter badge.
  - **True Incognito Mode** (`OffTheRecord` RAM-only profile — zero cookies, cache, or history persisted).
  - Chrome-style New Tab Page with Google Search bar and Quick Dial shortcuts.
  - Bookmarks, History, Find in Page, Desktop Site toggle, Zoom controls, Downloads manager, and optional Force Dark Mode for OLED screens.
- **High Security & Privacy:**
  - **Strict AppArmor confinement** (`policy_version: 2404.2`, OpenStore-compliant policy groups only).
  - **Native C++ Ad, Tracker & Crypto-Miner Shield** (`QWebEngineUrlRequestInterceptor`) with live blocked-request counter and per-site toggle.
  - **HTTPS-First** automatic upgrade for public HTTP navigations (with smart LAN/localhost bypass).
  - **Third-Party Cookie Blocking**, `DNT: 1` & `Sec-GPC: 1` headers, Chromium Site Isolation (`SitePerProcess`, `StrictOriginIsolation`), pop-up blocking, mixed-content blocking, explicit per-site permission prompts (Camera, Microphone, GPS, Notifications), and TLS certificate error protection.
  - Zero telemetry or background phone-home.

## Building for Ubuntu Touch / OpenStore

### Using Clickable (recommended)
```bash
clickable build --arch arm64
clickable review --arch arm64
```

### Prebuilt OpenStore `.click` Installer
Download the prebuilt `teknosearch.ihusky02_1.0.0_arm64.click` package from the [GitHub Releases](https://github.com/ihusky02/TeknoSearch/releases) page to install via OpenStore or directly on Ubuntu Touch 24.04-2.x.

## License
GNU General Public License v3.0 or later ([LICENSE](LICENSE)).
