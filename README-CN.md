# Maltex

<p align="center">
  <img src="Maltex/Assets.xcassets/AppIcon.appiconset/icon.png" width="128" height="128" alt="Maltex Logo">
  <br>
  <b>基于 SwiftUI 构建的原生 macOS 下载管理器。</b>
  <br>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MITNC--1.1-red.svg" alt="License: MITNC-1.1"></a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B-blue.svg" alt="macOS 14.0+">
  <img src="https://img.shields.io/badge/Apple%20Silicon-arm64-black.svg" alt="Apple Silicon arm64">
  <img src="https://img.shields.io/badge/Swift-6.0-orange.svg" alt="Swift 6.0">
</p>

Maltex 是广受欢迎的 [Motrix](https://motrix.app/zh-CN) 下载管理器的原生重构版本，专为 Apple Silicon Mac 打造。基于 SwiftUI、Swift 6 严格并发模型与 `aria2` 引擎，提供快速、清晰且深度融入 macOS 生态的下载体验。

[English](./README.md) | [简体中文]

<p align="center">
  <img src="assets/screenshots/zh/main-overview.png" width="100%" alt="Maltex 深色模式主窗口，展示下载列表与含分块进度条的任务检查器">
</p>

---

## 📸 界面预览

> 以下截图采集自隔离演示环境，使用虚构公开示例任务与 RFC 5737/3849 文档保留 IP，并对下载内容进行了模糊脱敏处理。

| 浅色模式与 BT 客户端列表 | 设置 — 引擎（`aria2-next` v3.1.5） |
| :---: | :---: |
| ![Maltex 浅色模式与实时 BT 客户端列表](assets/screenshots/zh/main-peers-light.png) | ![Maltex 引擎设置页，展示 aria2-next v3.1.5 内核能力](assets/screenshots/zh/settings-engine.png) |

| 设置 — BitTorrent 与 Tracker 管理 |
| :---: |
| <img src="assets/screenshots/zh/settings-bittorrent.png" width="72%" alt="Maltex BitTorrent 设置页，展示 Tracker 同步与预设源管理"> |

---

## 🚀 核心特性

- **原生界面与 Liquid Glass**：完全基于 SwiftUI 构建，采用 macOS 原生语义表面与 **macOS 26 Liquid Glass**（`GlassEffectContainer`、悬浮玻璃工具栏簇、侧边栏内核状态胶囊、底部状态栏胶囊与柔和滚动边缘过渡），同时兼容 macOS 14–15。
- **全新任务检查器（`⌘I`）**：贯通统一工具栏的按需侧边检查器，内置三段式原生标签：
  - **概览**：分块进度可视化条、已上传量、分享率、校验进度、完成时间、Info Hash v1/v2 一键复制、种子元数据，以及合并种子内置与运行期追加地址的折叠 Tracker 卡片。
  - **客户端 / 连接**：BT 实时已连接客户端列表（`aria2.getPeers`），自动解析客户端与版本（`PeerIDParser` 及原生 `peerClientName`），展示 IPv4/IPv6、做种与阻塞状态、拥有进度条、实时上下行速率并支持排序；HTTP/FTP 任务展示活跃服务器连接（`aria2.getServers`）。
  - **文件**：支持多文件 BT 任务运行期勾选/取消文件、文件搜索、相对子路径、单文件下载优先级（`aria2-next` v3）以及「还原 / 应用」草稿确认栏。
  - **多选汇总视图**：选中多个任务时展示合并大小、进度条、总已上传量、总速率与批量开始 / 暂停 / 删除操作。
- **高效任务管理**：工具栏搜索（按文件名或保存目录过滤）、任务行悬浮快捷操作（暂停 / 继续 / 在 Finder 中显示）、磁力链接重复下载检测与自动元数据确认，以及底部实时全局速率状态栏。
- **原生侧边栏设置**：采用 macOS 系统设置风格的单层 `NavigationSplitView` + `.formStyle(.grouped)` 布局，精简为 **常规 / 下载 / 网络与代理 / BitTorrent / 引擎** 五个互不重叠的分类，并在涉及引擎参数的页面底部提供统一的 **应用并重启内核** 操作条。
- **BitTorrent Tracker 管理**：内置 14 个预设开源 Tracker 源（`ngosang/trackerslist` 与 `XIU2/TrackersListCollection`）并收纳为可折叠双列网格，支持自定义源、启动自动同步与 8 路并发可达性探测（HTTP `HEAD` → `GET` 回退且复用代理配置 + BEP-15 UDP 握手探测）。
- **卓越性能**：内置从源码编译的纯 Apple Silicon `aria2` 1.37.0 核心，单服务器最大连接数解锁至 **128**，零 Homebrew 动态库运行时依赖（`AppleTLS` + 静态链接 `c-ares` 与 `libssh2`）。
- **实验性 `aria2-next` 引擎（v3.1.5）**：可选切换到 [aria2-next](https://github.com/AnInsomniacy/aria2-next)，并与标准 `aria2c` 保持严格的双内核能力隔离：
  - **ED2K 链接**（`ed2k://`）与 **迅雷链接**（`thunder://`）
  - **原生 HLS / DASH 流媒体下载**（`.m3u8` / `.mpd`），支持时长进度展示、直播录制收尾保存（`aria2.finishMedia`）与媒体断点重试（`aria2.retryMedia`）
  - **BitTorrent v2 与扩展控制**：单 GID 磁力选文件、单文件下载优先级（最高 / 高 / 正常 / 跳过）、手动重新汇报 Tracker（`aria2.forceBtAnnounce`）、文件完整性重校验（`aria2.forceBtRecheck`）与原生节点客户端名称识别
  - **移动未完成任务下载目录**（`aria2.moveDownload`）
  - 限速支持小数单位（如 `1.5M`）与仅做种并发排除（`--detach-share-only`）
  - 实验引擎启动失败时自动降级到稳定版 `aria2c`

  > 在 **设置 → 引擎 → 内核来源** 中启用。Maltex 基于运行时 `aria2.getVersion` 能力探测（`EngineCapabilities`）自动隔离两套内核的启动参数、RPC 扩展调用与设置项界面。
- **深度系统集成**：
  - **外观与语言**：在 **设置 → 常规** 中支持「跟随系统 / 浅色 / 深色」外观与「跟随系统 / 简体中文 / English」界面语言即时切换。
  - **菜单栏与 Dock**：支持菜单栏弹窗和/或 Dock 图标实时显示下载与上传速度。
  - **Safari 扩展**：内置 Safari 浏览器扩展（`Maltex Extension`），实现网页下载接管。
  - **URL Scheme 与文件关联**：支持 `maltex://`、`magnet:`、`thunder:`、`ed2k:` 协议及 `.torrent` 文件打开。
  - **Sparkle 自动更新**：内置 Sparkle 2 更新机制，并校验 `arm64` 硬件架构要求。
- **原生 Apple Silicon**：专为 Apple Silicon（`arm64`、macOS 14.0+）打造。

### 快捷键

| 快捷键 | 功能 |
| :--- | :--- |
| `⌘N` | 新建下载任务 |
| `⌘R` | 刷新任务列表 |
| `⌘I` | 显示 / 隐藏任务检查器 |
| `⌘,` | 打开设置 |

---

## 📦 安装与开发

### Homebrew
通过 Homebrew tap 安装 Maltex：
```bash
brew tap SteveShi/tap
brew install --cask maltex
```

也可以前往 [GitHub Releases](https://github.com/SteveShi/Maltex/releases) 下载最新 DMG 安装包。

### 环境要求
- macOS 14.0+（Apple Silicon `arm64`）
- Xcode 16.0+（Swift 6.0）
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)

### 构建步骤
1. **克隆仓库**：
   ```bash
   git clone https://github.com/SteveShi/Maltex.git
   cd Maltex
   ```
2. **生成 Xcode 工程**：
   ```bash
   xcodegen generate
   ```
3. **编译运行**：
   打开 `Maltex.xcodeproj`，选择 `Maltex` 运行目标并点击运行。

### 自动化验证
运行仓库不变量检查、代码规范检查与单元测试：
```bash
./scripts/verify.sh
```

---

## 🛠 技术栈

- **前端框架**：SwiftUI & Combine（Swift 6.0 严格并发）
- **核心引擎**：[aria2](https://aria2.github.io/) 1.37.0 / [aria2-next](https://github.com/AnInsomniacy/aria2-next) 3.1.5（实验性）
- **RPC 与编解码**：[Aria2Kit](https://github.com/baptistecdr/Aria2Kit)、[AnyCodable](https://github.com/Flight-School/AnyCodable)
- **自动更新**：[Sparkle](https://github.com/sparkle-project/Sparkle) 2
- **工程管理**：XcodeGen

---

## 🩺 问题排查

如果遇到引擎连接失败的问题：
1. **重置引擎**：强制结束残留的 `aria2c` 或 `aria2-next` 进程：
   ```bash
   pkill -9 aria2c aria2-next
   ```
2. **清理数据**：如果配置文件损坏，可以尝试清理应用数据目录：
   ```bash
   rm -rf ~/Library/Application\ Support/Maltex
   ```
3. **查看日志**：
   - **应用日志**：`~/Library/Application Support/Maltex/maltex.log`
   - **引擎日志**：`~/Library/Application Support/Maltex/aria2.log`
4. **`aria2-next` 降级**：如果实验性引擎启动失败，应用会自动降级到稳定版 `aria2c` 引擎。可查看 `maltex.log` 了解降级详情。

---

## 🤝 参与贡献

欢迎任何形式的贡献、Bug 报告或功能建议！请参阅 [贡献指南](./CONTRIBUTING.md) 了解更多信息。

## 📜 开源协议

Maltex 本身基于 [MIT + No Capture License (MITNC-1.1)](./LICENSE) 协议发布（源码可用协议，非 OSI 开源协议）。

内置打包的下载引擎 `aria2` 及 `aria2-next` 遵循 [GNU General Public License v2.0 (GPLv2)](https://www.gnu.org/licenses/old-licenses/gpl-2.0.html) 协议分发。详细的第三方组件许可及源码出引请参阅 [开源致谢声明 (ACKNOWLEDGEMENTS.md)](./ACKNOWLEDGEMENTS.md)。

---
*源自 Motrix，为 macOS 而生。*
