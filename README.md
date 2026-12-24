<div align="center">

# LaunchDeck

**新版 macOS（Tahoe / macOS 26+）原生启动台替代品 — 把熟悉的经典 Launchpad 手感以居中浮窗带回来**

*Native macOS Launchpad replacement for macOS Tahoe (26+) — custom drag-and-drop pages, one-click app hiding, and four-finger trackpad pinch.*

**简体中文** · [English](./README_EN.md) · **[🌐 在线交互体验 Demo](https://jayce-pm.github.io/LaunchDeck/)**

[![Live Demo](https://img.shields.io/badge/Live%20Demo-在线体验-007AFF?style=flat)](https://jayce-pm.github.io/LaunchDeck/)
[![Release](https://img.shields.io/github/v/release/jayce-pm/LaunchDeck?label=Release&color=007AFF)](https://github.com/jayce-pm/LaunchDeck/releases)
[![Downloads](https://img.shields.io/github/downloads/jayce-pm/LaunchDeck/total?label=Downloads&color=34C759)](https://github.com/jayce-pm/LaunchDeck/releases)
[![macOS](https://img.shields.io/badge/macOS-14.0%2B%20%7C%20Tahoe%2026%2B-000000?logo=apple&logoColor=white)](https://github.com/jayce-pm/LaunchDeck)
[![Swift](https://img.shields.io/badge/Swift-6.0%20Native-F05138?logo=swift&logoColor=white)](https://github.com/jayce-pm/LaunchDeck)
[![License](https://img.shields.io/badge/License-MIT-blue)](./LICENSE)

<br />

<img src="docs/images/preview-main.png" alt="LaunchDeck macOS 原生居中浮窗启动台替代品主界面：自定义拖拽排序与分页" width="880" />

</div>

---

## 为什么做 LaunchDeck？——写给习惯旧系统启动台的 macOS 用户

升级新版 macOS（Tahoe / macOS 26+）后，陪伴大家多年的经典「启动台（Launchpad）」被替换成了新的「应用」面板。对习惯旧系统操作方式的普通用户来说，每天打开软件都会遇到几个特别别扭的痛点：

- **不能自定义 App 位置，肌肉记忆全废了**：以前第一页放日常高频应用、第二页放工具软件，闭着眼睛都能点到；新版系统把图标顺序锁死，不仅无法自由拖拽排序和分页，更没法在第一页尾部留出空白做清爽分区。
- **塞满一堆用不着的系统 App，还没法藏起来**：国际象棋、词典、提示、打印中心、各种系统实用工具全混在常用软件中间，找个应用满屏都是干扰。
- **四指捏合的老习惯回不去了**：习惯了触控板四指一捏弹出应用台、双指一划翻页、按住图标拖着翻页的流畅直觉，新版体验割裂又别扭。

**LaunchDeck** 就是为了解决这些痛点而生的——**100% 原生 Swift + AppKit + SwiftUI 编写**（安装包仅 ~1.5 MB），零 Electron 内存负担，常驻后台秒开，让你重新拿回「怎么排、显示谁、怎么唤起」的完全控制权。

---

## 与系统自带「应用」面板对比

| 功能体验 | LaunchDeck | 新版 macOS 自带「应用」 | 旧版经典启动台（Launchpad） |
| :--- | :---: | :---: | :---: |
| 自由拖拽自定义 App 位置 | ✅ 120fps 跟手浮层拖拽 | ❌ 不支持 | ✅ 支持 |
| 多页独立排布 & 允许页尾留空 | ✅ 隔页互不干扰 | ❌ 单列表无自定义分页 | ✅ 支持 |
| 一键隐藏不需要的系统 / 第三方 App | ✅ 5 列网格点选隐藏与恢复 | ❌ 无法隐藏 | ❌ 无法隐藏 |
| 触控板四指捏合唤起 / 展开关闭 | ✅ 原生多点触控 + 灵敏度可调 | ⚠️ 体验割裂 | ✅ 支持 |
| 双指 1:1 跟手滑动翻页 | ✅ 支持 | ❌ 仅纵向滚动 | ✅ 支持 |
| 不遮挡全屏的居中毛玻璃浮窗 | ✅ 自动跟随鼠标所在屏幕 | ✅ 浮窗 | ❌ 全屏遮挡 |
| 中英文 + 拼音 / 首字母搜索 | ✅ 支持（如 `wx` 搜微信） | ⚠️ 仅系统基础匹配 | ⚠️ 仅基础匹配 |
| 自动感知新安装 / 卸载 App | ✅ FSEvents 实时监听不乱序 | ✅ 支持 | ⚠️ 偶发乱序 |

---

## 核心特性

### 1. 自由排版，真正隔页独立
- **120fps 原生浮层拖拽**：彻底告别系统拖拽延迟和松手卡顿，按住图标即刻跟手浮起、松手弹簧归位。
- **隔页不串页、允许页尾留空**：每页彼此独立，把第一页的应用移走或隐藏后，尾部自然留空，**不会**自动把第二页的应用拉上来打乱分组；切换网格密度（`6×4` / `7×4` / `8×5`）同样保持每页边界。
- **多种顺滑跨页方式**：拖动图标时靠近左右边缘渐隐区自动连续翻页，也支持拖住图标时按 `← / →` 或横向滚动翻页，路过中间页不打乱中间页布局。

### 2. 一键隐藏无用 App，应用台只留你常用的
- 点击右上角设置图标即可在 **5 列应用网格**中直接点选任意应用的显示 / 隐藏状态（支持一键隐藏系统实用工具、关键词快速查找，随时可恢复显示）。
- 首次启动自动预隐藏常见冷门系统工具，开箱即清爽。

<div align="center">
  <img src="docs/images/preview-settings.png" alt="LaunchDeck 5列应用网格管理界面：一键隐藏和恢复 macOS 系统及第三方应用" width="840" />
</div>

### 3. 延续旧系统直觉的触控板体验
- **四指捏合唤起 / 展开关闭**：原生对接 macOS 触控板多点触控，支持 4~5 指捏合秒开浮窗、张开收起，内置滑动防误触过滤与三档灵敏度调节。
- **双指 1:1 跟手滑动翻页**：触控板双指左右滑动与页面位置实时跟手，首尾页带阻尼回弹，也可通过底部圆点或键盘方向键切换。
- **不占全屏的居中毛玻璃浮窗**：自动跟随鼠标所在屏幕弹出，点击窗外或按 `Esc` 立即收起，不打断当前工作流。

### 4. 更多贴心细节
- **中英文 + 拼音 / 首字母搜索**：直接输入 `wx` 找微信、`jy` 找剪映，回车即刻启动。
- **自动监听安装与卸载**：基于 `FSEvents` 实时感知 `/Applications`、`/System/Applications` 与 `~/Applications`，新装 App 自动追加到末页，卸载自动清理，永不打乱既有排版。
- **开机静默常驻**：支持开机自启（`LaunchAgents`），默认隐藏顶部状态栏与程序坞图标，平时零存在感、用时零延迟（也可在设置中按需开启菜单栏或程序坞图标、以及 `⌥ Option + Space` / `F4` 备用快捷键）。

---

## 安装方式

### 方式一：直接下载 Release（推荐）

1. 前往 [Releases](https://github.com/jayce-pm/LaunchDeck/releases) 下载最新的 `LaunchDeck-v1.0.0-arm64.zip`。
2. 解压后将 `LaunchDeck.app` 拖入 `/Applications`（应用程序）文件夹。
3. 首次打开若 macOS 提示未签名应用，在终端执行一次解除隔离属性后即可正常打开：
   ```bash
   xattr -cr /Applications/LaunchDeck.app
   ```

### 方式二：从源码编译打包

只需安装 macOS Command Line Tools（无需安装几十 GB 的 Xcode）：

```bash
git clone https://github.com/jayce-pm/LaunchDeck.git
cd LaunchDeck
./scripts/build_app.sh
open dist/LaunchDeck.app
```

编译产物位于 `dist/LaunchDeck.app`，推荐复制到 `/Applications/` 后在设置里开启「开机自动启动并常驻后台」。

---

## 推荐配合：关闭系统自带捏合手势（避免冲突）

如果你习惯用四指捏合唤起 LaunchDeck，建议关闭新版 macOS 自带的捏合打开「应用」手势（可在 **系统设置 → 触控板 → 更多手势** 关闭，或在终端运行以下命令立即生效）：

```bash
defaults write com.apple.spotlight trackpadAppBrowseEnabled -bool false
defaults write com.apple.dock showLaunchpadGestureEnabled -int 0
killall Dock Spotlight
```

> 如以后想恢复系统默认手势，把上面的 `false` / `0` 改为 `true` / `1` 并重启 `Dock` 和 `Spotlight` 即可。

---

## 常见问题（FAQ）

<details>
<summary><strong>1. 升级 macOS Tahoe / macOS 26 后原来的启动台没了，LaunchDeck 可以完全替代吗？</strong></summary>

可以。你可以关闭系统自带的捏合打开「应用」手势，开启 LaunchDeck 的**四指捏合唤起**与**开机静默自启**，日常使用体验与经典启动台无缝衔接，并且比全屏启动台更轻盈，还多了自由隐藏无用 App 和拼音搜索能力。
</details>

<details>
<summary><strong>2. 首次打开提示「无法验证开发者」或「已损坏」怎么办？</strong></summary>

由于个人开源项目暂未购买 Apple Developer 商业签名证书，下载后可能触发 macOS Gatekeeper 隔离标记。将 `LaunchDeck.app` 放入 `/Applications` 后，在终端运行一次 `xattr -cr /Applications/LaunchDeck.app` 即可正常打开，或自行拉取源码本地执行 `./scripts/build_app.sh` 编译。
</details>

<details>
<summary><strong>3. 如何隐藏不想看到的系统自带工具或第三方 App？</strong></summary>

有两种方式：① 点击 LaunchDeck 右上角设置图标，在「应用显示」5 列网格里直接点击任意应用即可隐藏或恢复；② 在主界面右键点击任意应用图标，选择「隐藏此应用」。
</details>

<details>
<summary><strong>4. 为什么默认隐藏了顶部菜单栏和程序坞图标？怎么退出软件？</strong></summary>

为了让应用台像系统原生功能一样零存在感常驻，默认隐藏了状态栏与程序坞图标。你可以随时在 LaunchDeck 右上角设置 →「偏好设置」里开启菜单栏/程序坞图标，或者点击底部的「退出 LaunchDeck」按钮。
</details>

---

## 本地存储与隐私

- **纯本地离线运行**：不联网、无统计、不收集任何数据。
- **配置文件位置**：
  - 排版布局、隐藏列表与设置：`~/Library/Application Support/LaunchDeck/state.json`
  - 开机自启配置（开启时写入）：`~/Library/LaunchAgents/com.launchdeck.app.plist`

---

## 项目结构

```text
LaunchDeck/
├── Package.swift
├── Resources/
│   └── Info.plist
├── docs/images/                         # README 预览截图与封面图
├── scripts/
│   └── build_app.sh                     # Release 编译、图标生成、.app 打包与签名脚本
└── Sources/
    ├── CMultitouch/                     # MultitouchSupport 动态加载与 C 回调桥接
    │   ├── include/CMultitouch.h
    │   └── CMultitouch.c
    └── LaunchDeck/
        ├── LaunchDeckApp.swift          # 应用生命周期、单实例检测与状态栏管理
        ├── Models/
        │   ├── AppItem.swift            # 应用模型与中英文/拼音搜索索引
        │   └── DeckStore.swift          # 独立分页状态、隐藏清单与 JSON 持久化
        ├── Services/
        │   ├── AppScanner.swift         # 应用目录扫描与默认清理规则
        │   ├── AppDirectoryWatcher.swift # FSEvents 实时监听应用安装/卸载
        │   ├── IconCache.swift          # 高清应用图标线程安全缓存
        │   ├── MultitouchManager.swift  # 四指捏合状态机与防误触过滤
        │   ├── HotKeyManager.swift      # Carbon 全局快捷键管理
        │   └── LaunchAtLoginManager.swift # LaunchAgents 开机自启管理
        └── Views/
            ├── FloatingPanelController.swift # 无边框 NSPanel、双指跟手翻页与窗口控制
            ├── DeckRootView.swift       # 主浮窗容器、120fps 浮层拖拽与边缘渐隐翻页
            ├── AppGridPageView.swift    # 响应式网格度量与单页视图
            ├── AppTileView.swift        # 单个应用图标卡片与右键菜单
            └── SettingsSheetView.swift  # 5 列网格应用显示开关与偏好设置面板
```

---

## License

[MIT License](./LICENSE)
