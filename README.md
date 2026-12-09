<p align="center">
  <img src="docs/images/app-icon.png" width="128" height="128" alt="TokenManager Icon" />
</p>

<h1 align="center">TokenManager for macOS</h1>

<p align="center">
  <strong>原生 macOS 液态玻璃（Liquid Glass）菜单栏工具，一站式监控多个 Coding Agent 的配额、Token 消耗、成本估算与活跃热力图。</strong>
</p>

<p align="center">
  <a href="https://github.com/Ryan-Qiao/TokenManager/releases/latest">
    <img src="https://img.shields.io/github/v/release/Ryan-Qiao/TokenManager?style=flat-square&color=10b981" alt="Latest Release" />
  </a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B%20(Liquid%20Glass%20on%2026%2B)-0ea5e9?style=flat-square" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Arch-Apple%20Silicon%20(arm64)-6366f1?style=flat-square" alt="Apple Silicon" />
  <img src="https://img.shields.io/badge/Swift-6.0-f97316?style=flat-square" alt="Swift 6" />
</p>

---

## 界面预览

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/images/codex-view.jpg" alt="Codex 实时配额与热力图" />
      <br />
      <sub><strong>Codex</strong>：实时 5 小时 / 周限额、Plus 套餐、16 天成本趋势与 6 个月活动热力图</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/images/antigravity-view.jpg" alt="Antigravity 本地消耗统计" />
      <br />
      <sub><strong>Antigravity</strong>：近 5 小时 / 7 天实测 Token 消耗、主力模型与成本估算</sub>
    </td>
  </tr>
</table>

---

## 核心特性

- **原生 macOS 液态玻璃质感**：基于 SwiftUI + AppKit（`NSPanel` + macOS 26+ 原生 `NSGlassEffectView`）打造，常驻顶部菜单栏，不占 Dock，支持 **Pin 置顶跨全屏 Space 悬浮**与全局快捷键 **`⌘ ⇧ U`** 秒开。
- **多 Agent 统一监控**：
  - **总览页**：一眼汇总所有已启用 Agent 的近 1 天 / 30 天 Token、近 30 天估算成本与全局活跃热力图。
  - **Codex**：网络优先直连实时拉取 **5 小时限额**、**周限额**、重置倒计时与套餐信息，并增量合并 `~/.codex/` 本地 JSONL 与 SQLite 历史会话。
  - **Antigravity**：增量扫描 `~/.gemini/antigravity/brain/` 本地对话日志，精确统计 Token、30 天主力模型、成本趋势与热力图。
  - **DeepSeek**：接入官方 Balance API 实时查询账户余额与赠金。
- **多维度交互图表**：
  - **16 天成本估算柱状图**：鼠标悬浮实时跟随显示具体日期、估算金额与 Token 数（估算值 · 非账单）。
  - **Token 活动矩阵**：支持 **`每天` / `每周` / `累计`** 三种视图即时切换，同样支持无抖动悬浮跟随提示。
- **实时刷新与低额度预警**：
  - 基于 macOS **`FSEvents`** 监听本地日志目录（2 秒防抖），每完成一轮对话自动刷新；支持自定义网络轮询间隔（5 / 10 / 30 分钟 / 仅手动）与休眠唤醒刷新。
  - 剩余配额降至 **≤ 20% / ≤ 10%** 时推送原生 macOS 系统通知（同周期自动去重不刷屏）。
- **隐私与轻量**：
  - 常驻内存极低；本地预聚合存储于 `~/Library/Application Support/TokenManager/usage.sqlite`，API 凭证以 `0600` 权限存于应用私有本地配置，绝不上传对话内容或代码。

---

## 下载与安装

### 方式一：直接下载 DMG（推荐）

1. 前往 [**Releases 页面**](https://github.com/Ryan-Qiao/TokenManager/releases/latest) 下载 `TokenManager-v1.0.0-macos-arm64.dmg`。
2. 双击打开 `.dmg`，将 `TokenManager.app` 拖入右侧 **`Applications`（应用程序）** 文件夹。
3. **首次打开解除 Gatekeeper 拦截**：由于当前版本使用本地自签名（尚未经过 Apple 付费公证），首次打开如提示「无法验证开发者」或「已损坏」，在终端执行一行命令即可正常打开：

```bash
xattr -cr /Applications/TokenManager.app
open /Applications/TokenManager.app
```

> **系统要求**：Apple Silicon（M1 / M2 / M3 / M4）Mac，macOS 14.0 及以上（macOS 26/27 自动启用原生 Liquid Glass 材质）。

### 方式二：从源码编译安装

需要 Xcode 16+ / Swift 6.0+：

```bash
git clone https://github.com/Ryan-Qiao/TokenManager.git
cd TokenManager
./scripts/bundle_app.sh --install
open /Applications/TokenManager.app
```

---

## 使用说明

- **唤起/隐藏面板**：点击顶部菜单栏图标，或随时按下全局快捷键 **`⌘ ⇧ U`**。
- **右键菜单栏图标**：快速刷新、切换置顶、打开偏好设置或退出应用。
- **DeepSeek 余额配置**：点击面板右下角齿轮图标，填入 DeepSeek API Key 即可实时查询余额；如果不使用 DeepSeek，也可以在设置中直接关闭该 Agent。
- **开机自动启动**：安装到 `/Applications` 后，可在偏好设置中一键开启「开机自动启动」。

---

## 技术栈

- **语言与框架**：Swift 6、SwiftUI、AppKit（`NSPanel`、`NSGlassEffectView` / `NSVisualEffectView`、`NSStatusItem`）
- **系统能力**：`FSEvents`（CoreServices）、`Carbon` 全局热键、`UserNotifications`、`SMAppService`
- **数据存储**：原生 `SQLite3`（WAL 模式 + 断点续读增量预聚合）
