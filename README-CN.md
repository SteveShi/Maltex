# Maltex

<p align="center">
  <img src="Maltex/Assets.xcassets/AppIcon.appiconset/icon.png" width="128" height="128" alt="Maltex Logo">
  <br>
  <b>基于 SwiftUI 构建的强大原生 macOS 下载工具。</b>
  <br>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MITNC--1.0-red.svg" alt="License: MITNC-1.0"></a>
</p>

Maltex 是广受欢迎的 [Motrix](https://motrix.app/zh-CN) 下载管理器的原生重构版本，专为 macOS 生态系统设计。通过充分利用 SwiftUI 的性能优势和 `aria2` 引擎的稳定性，Maltex 为您提供更快速、更高效且深度集成的下载体验。

[English](./README.md) | [简体中文]

---

## 🚀 核心特性

- **纯原生 UI**: 完全基于 SwiftUI 构建，交互流畅，完美契合 macOS 系统审美。
- **全协议支持**: 轻松处理 HTTP、FTP、BitTorrent、磁力链接 (Magnet) 等协议；启用实验内核后还支持 ED2K 与迅雷链接。
- **卓越性能**: 内置从源码编译的纯 Apple Silicon `aria2` 1.37.0 核心，单服务器最大连接数解锁至 **128**，零第三方动态库依赖。
- **实验性 aria2-next 引擎（v3.1.5）**: 可选切换到 [aria2-next](https://github.com/AnInsomniacy/aria2-next) 引擎，并与标准 `aria2c` 保持严格的双内核能力隔离：
  - **ED2K 链接**（`ed2k://`）与 **迅雷链接**（`thunder://`）原生支持
  - **原生 HLS / DASH 流媒体下载**（`.m3u8` / `.mpd`），支持时长进度展示、直播录制收尾保存及媒体断点重试
  - **BitTorrent v2 与扩展控制**：单 GID 磁力选文件、单文件下载优先级（最高 / 高 / 正常 / 跳过）、手动重新汇报 Tracker、文件完整性重校验与原生节点客户端识别
  - **移动未完成任务下载目录**（`aria2.moveDownload`）
  - 限速支持小数单位（如 `1.5M`）与仅做种并发排除（`--detach-share-only`）
  - 引擎启动失败时自动降级到稳定版 aria2

  > 在 **偏好设置 → Aria2 → 内核来源** 中启用。Maltex 基于运行时 `aria2.getVersion` 能力探测自动隔离两套内核的启动参数、RPC 扩展调用与设置项界面。
- **智能引擎管理**: 自动管理下载引擎的生命周期，开箱即用，无需繁琐配置。
- **深度系统集成**:
  - **菜单栏组件**: 实时监控下载/上传速度，通过菜单栏快速管理任务。
  - **外观模式切换**: 在 **偏好设置 → 常规** 中支持「跟随系统 / 浅色 / 深色」即时切换。
  - **Safari 扩展**: 内置 Safari 浏览器扩展，实现无缝网页下载接管。
- **原生 Apple Silicon**: 专为 Apple Silicon（`arm64`、macOS 14.0+）打造。

## 📦 安装与开发

Maltex 目前处于活跃开发阶段，您可以从源码构建以体验最新功能。

### Homebrew
可以通过 Homebrew tap 安装：
```bash
brew tap SteveShi/tap
brew install --cask maltex
```

### 环境要求
- macOS 14.0+
- Xcode 15.0+
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)

### 构建步骤
1. **克隆仓库**:
   ```bash
   git clone https://github.com/SteveShi/Maltex.git
   cd Maltex
   ```
2. **生成 Xcode 工程**:
   ```bash
   xcodegen generate
   ```
3. **编译运行**:
   打开 `Maltex.xcodeproj`，选择 `Maltex`运行目标并点击运行。

## 🛠 技术栈

- **前端框架**: SwiftUI & Combine
- **核心引擎**: [aria2](https://aria2.github.io/) / [aria2-next](https://github.com/AnInsomniacy/aria2-next)（实验性）
- **通讯协议**: [Aria2Kit](https://github.com/baptistecdr/Aria2Kit) (RPC)
- **网络请求**: Alamofire
- **工程管理**: XcodeGen

## 🩺 问题排查

如果遇到引擎连接失败的问题：
1. **重置引擎**: 强制结束残留的 `aria2c` 或 `aria2-next` 进程：
   ```bash
   pkill -9 aria2c aria2-next
   ```
2. **清理数据**: 如果配置文件损坏，可以尝试清理应用数据目录：
   ```bash
   rm -rf ~/Library/Application\ Support/Maltex
   ```
3. **查看日志**:
   - **应用日志**: `~/Library/Application Support/Maltex/maltex.log`
   - **引擎日志**: `~/Library/Application Support/Maltex/aria2.log`
4. **aria2-next 问题**: 如果实验性引擎失败，应用会自动降级到稳定版 aria2 引擎。查看 `maltex.log` 了解降级信息。

## 🤝 参与贡献

欢迎任何形式的贡献、Bug 报告或功能建议！请参阅 [贡献指南](./CONTRIBUTING.md) 了解更多信息。

## 📜 开源协议

Maltex 本身基于 [MIT 协议](./LICENSE) 开源。

内置打包的下载引擎 `aria2` 及 `aria2-next` 遵循 [GNU General Public License v2.0 (GPLv2)](https://www.gnu.org/licenses/old-licenses/gpl-2.0.html) 协议分发。详细的第三方组件许可及源码出引请参阅 [开源致谢声明 (ACKNOWLEDGEMENTS.md)](./ACKNOWLEDGEMENTS.md)。

---
*源自 Motrix，为 macOS 而生。*

