# Maltex

<p align="center">
  <img src="Maltex/Assets.xcassets/AppIcon.appiconset/icon.png" width="128" height="128" alt="Maltex Logo">
  <br>
  <b>A powerful, native download manager for macOS, built with SwiftUI.</b>
  <br>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MITNC--1.1-red.svg" alt="License: MITNC-1.1"></a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B-blue.svg" alt="macOS 14.0+">
  <img src="https://img.shields.io/badge/Apple%20Silicon-arm64-black.svg" alt="Apple Silicon arm64">
  <img src="https://img.shields.io/badge/Swift-6.0-orange.svg" alt="Swift 6.0">
</p>

Maltex is a native rewrite of the popular [Motrix](https://motrix.app) download manager, designed specifically for Apple Silicon Macs. Built with SwiftUI, Swift 6 strict concurrency, and the `aria2` engine, Maltex delivers a fast, crisp, and deeply integrated download experience.

[English] | [简体中文](./README-CN.md)

<p align="center">
  <img src="assets/screenshots/en/main-overview.png" width="100%" alt="Maltex main window in Dark Mode showing active downloads and the Task Inspector with piece progress heatmap">
</p>

---

## 📸 Screenshots

> Screenshots were captured from an isolated showcase environment with synthetic sample data, RFC 5737/3849 documentation IPs, and blurred download contents.

| Light Mode & Live BitTorrent Peers | Settings — Engine (`aria2-next` v3.1.5) |
| :---: | :---: |
| ![Maltex Light Mode with live BitTorrent Peers tab](assets/screenshots/en/main-peers-light.png) | ![Maltex Engine Settings showing aria2-next v3.1.5 capabilities](assets/screenshots/en/settings-engine.png) |

| Settings — BitTorrent & Tracker Management |
| :---: |
| <img src="assets/screenshots/en/settings-bittorrent.png" width="72%" alt="Maltex BitTorrent Settings showing tracker sync and preset source management"> |

---

## 🚀 Key Features

- **Native macOS UI & Liquid Glass**: Built entirely with SwiftUI using native semantic surfaces and **macOS 26 Liquid Glass** (`GlassEffectContainer`, floating glass toolbar clusters, sidebar engine status capsule, bottom status bar capsules, and soft scroll edge effects), with full compatibility for macOS 14–15.
- **Redesigned Task Inspector (`⌘I`)**: On-demand native Inspector spanning the unified toolbar with three segmented tabs:
  - **Overview**: piece progress heatmap bar, uploaded bytes, share ratio, verification progress, completion time, one-click Info Hash v1/v2 copy, torrent metadata, and collapsible embedded/runtime trackers.
  - **Peers / Connections**: live BitTorrent peers (`aria2.getPeers`) with client detection (`PeerIDParser` and native `peerClientName`), IPv4/IPv6 endpoints, seeder/choke badges, progress bars, and sorting; active server connections (`aria2.getServers`) for HTTP/FTP tasks.
  - **Files**: runtime BitTorrent file selection with search, relative subfolder paths, per-file download priority (on `aria2-next` v3), and a draft Revert/Apply bar.
  - **Multi-Selection Summary**: combined size, progress bar, total uploaded bytes, aggregate speed, and batch start/pause/delete actions.
- **Fast Task Management**: Toolbar search (by filename or save folder), hover quick actions (pause, resume, or reveal in Finder), duplicate magnet detection with re-download confirmation, automatic magnet metadata confirmation, and a live aggregate status bar.
- **Native Sidebar Settings**: Redesigned macOS System Settings layout (`NavigationSplitView` + `.formStyle(.grouped)`) with 5 non-overlapping categories — **General**, **Downloads**, **Network**, **BitTorrent**, and **Engine** — plus a unified **Apply & Restart Engine** footer across engine-backed panes.
- **BitTorrent Tracker Management**: 14 preset open-source tracker sources (`ngosang/trackerslist` and `XIU2/TrackersListCollection`) in a collapsible 2-column grid, custom source support, automatic sync on launch, and 8-way concurrent reachability probing (HTTP `HEAD` → `GET` fallback with proxy support + BEP-15 UDP connect handshakes).
- **High Performance**: Powered by a pure Apple Silicon `aria2` 1.37.0 core compiled from source with up to **128 connections per server** and zero Homebrew runtime dylib dependencies (`AppleTLS`, statically linked `c-ares` and `libssh2`).
- **Experimental `aria2-next` Engine (v3.1.5)**: Optionally switch to [aria2-next](https://github.com/AnInsomniacy/aria2-next) with strict runtime capability isolation from bundled `aria2c`:
  - **ED2K links** (`ed2k://`) and **Thunder links** (`thunder://`)
  - **Native HLS / DASH stream downloads** (`.m3u8` / `.mpd`) with duration progress, live recording finalization (`aria2.finishMedia`), and native media retry (`aria2.retryMedia`)
  - **BitTorrent v2 & extended controls**: single-GID magnet file selection, per-file download priority (`off` / `normal` / `high` / `top`), forced tracker re-announce (`aria2.forceBtAnnounce`), integrity recheck (`aria2.forceBtRecheck`), and native peer client names
  - **Move unfinished download directory** (`aria2.moveDownload`)
  - Decimal units for speed limits (e.g. `1.5M`) and share-only seeding exclusion (`--detach-share-only`)
  - Automatic fallback to stable `aria2c` if the experimental engine fails to start

  > Enable it under **Settings → Engine → Engine Source**. Maltex automatically isolates engine-specific CLI flags, RPC calls, and settings UI based on runtime `aria2.getVersion` capability detection (`EngineCapabilities`).
- **Deep System Integration**:
  - **Appearance & Language**: Switch between `System` / `Light` / `Dark` appearances and `System` / `简体中文` / `English` interface languages in **Settings → General**.
  - **Menu Bar & Dock**: Live download/upload speed indicators in the Menu Bar Extra popover and/or Dock icon.
  - **Safari Extension**: Bundled Safari Web Extension (`Maltex Extension`) for download capture.
  - **URL Schemes & File Associations**: Supports `maltex://`, `magnet:`, `thunder:`, `ed2k:`, and `.torrent` files.
  - **Sparkle Auto-Updates**: Built-in Sparkle 2 updates with `arm64` hardware requirement checks.
- **Apple Silicon Native**: Built exclusively for Apple Silicon (`arm64`) Macs on macOS 14.0+.

### Keyboard Shortcuts

| Shortcut | Action |
| :--- | :--- |
| `⌘N` | New download task |
| `⌘R` | Refresh task list |
| `⌘I` | Toggle Task Inspector |
| `⌘,` | Open Settings |

---

## 📦 Installation & Development

### Homebrew
Install Maltex via Homebrew tap:
```bash
brew tap SteveShi/tap
brew install --cask maltex
```

You can also download the latest DMG from [GitHub Releases](https://github.com/SteveShi/Maltex/releases).

### Prerequisites
- macOS 14.0+ (Apple Silicon `arm64`)
- Xcode 16.0+ (Swift 6.0)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)

### Build Instructions
1. **Clone the repository**:
   ```bash
   git clone https://github.com/SteveShi/Maltex.git
   cd Maltex
   ```
2. **Generate the Xcode project**:
   ```bash
   xcodegen generate
   ```
3. **Open and run**:
   Open `Maltex.xcodeproj` and run the `Maltex` target.

### Verification
Run the full invariant, lint, and unit test suite:
```bash
./scripts/verify.sh
```

---

## 🛠 Technology Stack

- **Frontend**: SwiftUI & Combine (Swift 6.0 strict concurrency)
- **Backend Engine**: [aria2](https://aria2.github.io/) 1.37.0 / [aria2-next](https://github.com/AnInsomniacy/aria2-next) 3.1.5 (experimental)
- **RPC & Encoding**: [Aria2Kit](https://github.com/baptistecdr/Aria2Kit), [AnyCodable](https://github.com/Flight-School/AnyCodable)
- **Updates**: [Sparkle](https://github.com/sparkle-project/Sparkle) 2
- **Project Management**: XcodeGen

---

## 🩺 Troubleshooting

If you encounter engine connection issues:
1. **Reset Engine**: Force quit any residual `aria2c` or `aria2-next` processes:
   ```bash
   pkill -9 aria2c aria2-next
   ```
2. **Clear Data**: If configuration files are corrupted, try clearing the app data:
   ```bash
   rm -rf ~/Library/Application\ Support/Maltex
   ```
3. **Check Logs**:
   - **App Logs**: `~/Library/Application Support/Maltex/maltex.log`
   - **Engine Logs**: `~/Library/Application Support/Maltex/aria2.log`
4. **`aria2-next` Fallback**: If the experimental engine fails to start, Maltex automatically falls back to the stable `aria2c` engine. Check `maltex.log` for fallback details.

---

## 🤝 Contributing

Contributions, bug reports, and feature requests are welcome! Please check the [Contributing Guidelines](./CONTRIBUTING.md) for more information.

## 📜 License

Maltex itself is released under the [MIT + No Capture License (MITNC-1.1)](./LICENSE) — a source-available license (not OSI open source).

The bundled download engines `aria2` and `aria2-next` are distributed under the [GNU General Public License v2.0 (GPLv2)](https://www.gnu.org/licenses/old-licenses/gpl-2.0.html). For details on third-party licenses and source references, please refer to [ACKNOWLEDGEMENTS.md](./ACKNOWLEDGEMENTS.md).

---
*Inspired by Motrix. Reborn for macOS.*
