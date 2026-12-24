<div align="center">

# LaunchDeck

**轻量、丝滑的 macOS 原生居中浮窗应用台（Launchpad 替代品）**

*A lightweight, native SwiftUI + AppKit floating app launcher for macOS with custom page layouts, app hiding, and four-finger trackpad pinch.*

![macOS](https://img.shields.io/badge/macOS-14.0%2B-000000?logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-6.0-F05138?logo=swift&logoColor=white)
![License](https://img.shields.io/badge/License-MIT-blue)

</div>

---

## 为什么做 LaunchDeck？

新版 macOS 的自带「应用」台取消了自由排版，而且会把大量日常用不到的系统工具全部堆在列表里。**LaunchDeck** 使用纯原生 **Swift + AppKit + SwiftUI** 构建，零 Electron 开销、秒开常驻，把干净可控的应用启动体验带回 macOS。

## 核心特性

- **原生毛玻璃居中浮窗**：基于 `NSPanel` 与 `NSVisualEffectView`，自动跟随鼠标所在屏幕居中弹出；点击窗外或按 `Esc` 立即收起。
- **120fps 跟手拖拽排序与独立分页**：
  - 纯原生手势浮层拖拽，零起手延迟、零松手卡顿；
  - **严格隔页独立**：允许每页尾部自由留空，不会自动把下一页应用往前补位；
  - 拖动时支持**左右边缘渐隐区连续翻页**、**键盘 `← / →` 翻页**及**横向滚动翻页**，路过中间页不打乱原有布局。
- **双指跟手横向滑动翻页**：支持触控板 1:1 跟手滑动 + 首尾阻尼回弹，亦可用底部圆点或方向键翻页。
- **网格化应用显示管理**：点击右上角设置图标即可在 5 列应用网格中一键点击切换任意应用的显示 / 隐藏状态（支持一键隐藏系统实用工具与全部恢复）。
- **实时中英文 / 拼音搜索**：支持应用中文名、英文名、拼音全拼与拼音首字母检索，回车直达启动。
- **自动监听安装与卸载**：基于 `FSEvents` 实时监控 `/Applications`、`/System/Applications` 与 `~/Applications`，新装应用自动追加到末页，卸载应用自动清理。
- **四指捏合唤起 & 常驻后台**：
  - 原生对接触控板多点触控，支持 **4~5 指捏合唤起 / 展开关闭**（自带滑动防误触过滤与三档灵敏度调节）；
  - 支持备用全局快捷键（`⌥ Option + Space`、`F4`、`⌃ Control + Space`）；
  - 支持开机静默自启（`LaunchAgents`），默认隐藏顶部状态栏和程序坞图标，也可在设置中按需开启。

---

## 安装方式

### 方式一：直接下载 Release（推荐）

1. 前往 [Releases](https://github.com/dadadazhou/LaunchDeck/releases) 下载最新的 `LaunchDeck-v1.0.0-arm64.zip`。
2. 解压后将 `LaunchDeck.app` 拖入 `/Applications`（应用程序）文件夹。
3. 首次打开若 macOS 提示未签名开发者，请在终端执行一次解除隔离属性后即可正常打开：
   ```bash
   xattr -cr /Applications/LaunchDeck.app
   ```

### 方式二：从源码编译打包

只需安装 macOS Command Line Tools（无需完整 Xcode）：

```bash
git clone https://github.com/dadadazhou/LaunchDeck.git
cd LaunchDeck
./scripts/build_app.sh
open dist/LaunchDeck.app
```

编译产物位于 `dist/LaunchDeck.app`，支持将其复制到 `/Applications/` 后在设置内勾选「开机自动启动并常驻后台」。

---

## 使用提示：关闭系统自带捏合手势（避免冲突）

为避免四指捏合时同时触发系统自带的应用台，建议在 **系统设置 → 触控板 → 更多手势** 中关闭「启动台 / 应用」手势；也可以直接在终端执行以下命令关闭并立即生效：

```bash
defaults write com.apple.spotlight trackpadAppBrowseEnabled -bool false
defaults write com.apple.dock showLaunchpadGestureEnabled -int 0
killall Dock Spotlight
```

如需恢复系统默认手势，将上述 `false` / `0` 改为 `true` / `1` 后重启 `Dock` 和 `Spotlight` 即可。

---

## 数据存储与隐私

- **完全离线运行**：不请求任何网络接口，不采集任何遥测数据。
- **本地配置路径**：
  - 页面布局、隐藏清单与偏好设置：`~/Library/Application Support/LaunchDeck/state.json`
  - 开机自启配置（开启时生成）：`~/Library/LaunchAgents/com.launchdeck.app.plist`

---

## 项目结构

```text
LaunchDeck/
├── Package.swift
├── Resources/
│   └── Info.plist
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
            └── SettingsSheetView.swift  # 网格化应用显示开关与偏好设置面板
```

---

## License

[MIT License](./LICENSE)
