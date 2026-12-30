# Maltex

<p align="center">
  <img src="Maltex/Assets.xcassets/AppIcon.appiconset/icon.png" width="128" height="128" alt="Maltex Logo">
  <br>
  <b>A powerful, native download manager for macOS, built with SwiftUI.</b>
  <br>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MITNC--1.0-red.svg" alt="License: MITNC-1.0"></a>
</p>

Maltex is a native rewrite of the popular [Motrix](https://motrix.app) download manager, designed specifically for the macOS ecosystem. By leveraging the power of SwiftUI and the robustness of the `aria2` engine, Maltex delivers a fast, efficient, and deeply integrated download experience.

[English] | [简体中文](./README-CN.md)

---

## 🚀 Key Features

- **Pure Native UI**: Built entirely with SwiftUI for a smooth, responsive interface that matches the macOS aesthetic.
- **Versatile Protocol Support**: Effortlessly handle HTTP, FTP, BitTorrent, and Magnet links — plus ED2K and Thunder links when the experimental engine is enabled.
- **High Performance**: Powered by a pure Apple Silicon `aria2` 1.37.0 core compiled from source with up to **128 connections per server** and zero third-party runtime dependencies.
- **Experimental aria2-next Engine (v3.1.5)**: Optionally switch to the [aria2-next](https://github.com/AnInsomniacy/aria2-next) engine with strict runtime capability isolation from bundled `aria2c`:
  - **ED2K links** (`ed2k://`) and **Thunder links** (`thunder://`)
  - **Native HLS / DASH stream downloads** (`.m3u8` / `.mpd`), including duration progress, live recording finalization, and native media retry
  - **BitTorrent v2 & extended controls**: single-GID magnet file selection, per-file download priority (`off`/`normal`/`high`/`top`), forced tracker re-announce & integrity recheck, and native peer client names
  - **Move unfinished download directory** (`aria2.moveDownload`)
  - Decimal units for speed limits (e.g. `1.5M`) and share-only seeding control (`--detach-share-only`)
  - Automatic fallback to the stable aria2 if the engine fails to start

  > Enable it under **Preferences → Aria2 → Engine Source**. Maltex automatically isolates engine-specific CLI flags, RPC calls, and settings UI based on runtime `aria2.getVersion` capability detection.
- **Smart Engine Management**: Automatically handles the lifecycle of the download engine—just open the app and start downloading.
- **Deep System Integration**:
  - **Menu Bar Extra**: Monitor real-time download/upload speeds and manage tasks directly from the menu bar.
  - **Appearance Mode**: Switch between System, Light, and Dark appearances in **Preferences → General**.
  - **Safari Extension**: Integrated Safari Web Extension for seamless download capturing.
- **Apple Silicon Native**: Built exclusively for Apple Silicon (`arm64`) Macs on macOS 14.0+.

## 📦 Installation & Development

Maltex is currently in active development. You can build it from source to try the latest features.

### Homebrew
You can install Maltex via Homebrew tap:
```bash
brew tap SteveShi/tap
brew install --cask maltex
```

### Prerequisites
- macOS 14.0+
- Xcode 15.0+
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)

### Build Instructions
1. **Clone the repository**:
   ```bash
   git clone https://github.com/SteveShi/Maltex.git
   cd Maltex
   ```
2. **Generate the Xcode Project**:
   ```bash
   xcodegen generate
   ```
3. **Open and Run**:
   Open `Maltex.xcodeproj` and run the `Maltex` target.

## 🛠 Technology Stack

- **Frontend**: SwiftUI & Combine
- **Backend Engine**: [aria2](https://aria2.github.io/) / [aria2-next](https://github.com/AnInsomniacy/aria2-next) (experimental)
- **Communication**: [Aria2Kit](https://github.com/baptistecdr/Aria2Kit) (RPC)
- **Networking**: Alamofire
- **Project Management**: XcodeGen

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
4. **aria2-next Issues**: If the experimental engine fails, the app automatically falls back to the stable aria2 engine. Check `maltex.log` for fallback messages.

## 🤝 Contributing

Contributions, bug reports, and feature requests are welcome! Please check the [Contributing Guidelines](./CONTRIBUTING.md) for more information.

## 📜 License

Maltex itself is released under the [MIT License](./LICENSE).

The bundled download engine `aria2` / `aria2-next` is distributed under the [GNU General Public License v2.0 (GPLv2)](https://www.gnu.org/licenses/old-licenses/gpl-2.0.html). For details on third-party licenses and source code references, please refer to [ACKNOWLEDGEMENTS.md](./ACKNOWLEDGEMENTS.md).

---
*Inspired by Motrix. Reborn for macOS.*

