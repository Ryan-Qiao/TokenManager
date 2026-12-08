# TokenManager

原生 macOS 桌面悬浮小工具，用于统一监控多个 Coding Agent（Codex、Antigravity、DeepSeek、Grok 等）的配额进度、订阅方案、Token 消耗、成本估算与活跃热力图。

## 技术栈
- Swift 6 + SwiftUI + AppKit (`NSPanel` / `NSVisualEffectView` / `NSStatusItem`)
- Swift Charts + SwiftUI `Canvas`
- SQLite (`GRDB.swift`) + macOS Keychain

## 开发里程碑
- **M1**：原生悬浮面板、折叠悬浮胶囊、菜单栏常驻、总览与单 Agent 详情页 UI 骨架 + SQLite/Keychain 底座
- **M2**：Codex / Antigravity 本地日志增量采集、模型定价引擎、DeepSeek 官方 API 接入
- **M3**：Codex / Antigravity 订阅额度探测、Grok 网页版会话限额探测、低额度系统通知与偏好设置
