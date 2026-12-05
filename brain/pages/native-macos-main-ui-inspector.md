---
id: native-macos-main-ui-inspector
title: "主界面采用原生 macOS 语义表面与显式按需系统 Inspector"
category: decision
status: active
tags: [ui, macos, swiftui, inspector]
created: "2026-12-05T05:11:38"
updated: "2026-12-05T05:11:38"
---

<!-- compiled_truth -->
## 决策内容

Maltex 主窗口统一采用 macOS 14+ 原生双栏 `NavigationSplitView` + 按需系统 `.inspector(isPresented:)` 架构：

1. **原生语义表面替代 `.hudWindow`**：主窗口不再使用 `VisualEffectView(material: .hudWindow)` 或 `.scrollContentBackground(.hidden)`，也不再强制 `titlebarAppearsTransparent = true`。左侧边栏使用原生 `.listStyle(.sidebar)`，中间列表使用原生 `.listStyle(.inset)`，Inspector 信息块使用 `Color(nsColor: .controlBackgroundColor)` + `separatorColor` 细描边，确保浅色/深色模式与任意壁纸下均保持高可读性。
2. **显式按需开关 `.inspector`**：`isInspectorPresented` 必须保持为纯粹的 `@State`，绝不由 `taskStore.tasks` 轮询计算，也**严禁在单击选中任务时自动弹出**。仅响应工具栏 `sidebar.right` 按钮、`⌘I`、右键「显示任务详情」或列表双击（`primaryAction`），并同时支持单选详情、多选汇总与空选择三态。
3. **默认窗口尺寸与窄窗策略**：主窗口设置 `.defaultSize(width: 1020, height: 640)`（最小 `850 × 520`），常规窗口下展开 Inspector 不会挤压或折叠左侧边栏；窄于 ~920pt 时遵循系统原生自动折叠行为。
4. **底部与工具栏分工**：侧栏底部保留轻量的内核状态条；中间列表底部状态栏展示当前视图任务计数与全局实时 `↓`/`↑` 速度；工具栏保留高频动作、次级菜单、`.searchable` 与 Inspector 开关。

## 替代方案与取舍

- **未采纳：纯双栏 + Popover/Sheet 详情弹窗**：连续对比多个任务文件与连接数时不如可钉住的 `.inspector` 顺手。
- **未采纳：底部横向折叠抽屉**：在默认窗口高度下上下空间局促，视觉偏重型工程工具。
- **反模式（已废弃）**：手工 `HStack` 拼接 320pt 右侧栏 + 双层 `.hudWindow` + 单击自动展开（v1.2.2 方案），外观不透明且交互强侵入。


## Timeline

- time: 2026-12-05T05:11:38
  kind: decision
  summary: "Created this page: 主界面采用原生 macOS 语义表面与显式按需系统 Inspector"
  source: docs/superpowers/specs/2026-12-05-main-ui-redesign-design.md
  affects: [native-macos-main-ui-inspector]

- time: 2026-12-05T05:11:38
  kind: decision
  summary: "定型主界面三层原生语义表面与显式开关 .inspector 规范，彻底淘汰 .hudWindow 与单击自动弹窗"
  source: docs/superpowers/specs/2026-12-05-main-ui-redesign-design.md
  affects: [native-macos-main-ui-inspector]
