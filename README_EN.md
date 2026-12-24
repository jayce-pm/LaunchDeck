<div align="center">

# LaunchDeck

**A Lightweight, Native macOS Launchpad Replacement for macOS Tahoe (26+)**

*Bring back custom drag-and-drop app layouts, independent pages, one-click app hiding, and four-finger trackpad pinch in a clean floating panel.*

[简体中文](./README.md) · **English** · **[🌐 Try Interactive Live Demo](https://jayce-pm.github.io/LaunchDeck/)**

[![Live Demo](https://img.shields.io/badge/Live%20Demo-Try%20in%20Browser-007AFF?style=flat)](https://jayce-pm.github.io/LaunchDeck/)
[![Release](https://img.shields.io/github/v/release/jayce-pm/LaunchDeck?label=Release&color=007AFF)](https://github.com/jayce-pm/LaunchDeck/releases)
[![Downloads](https://img.shields.io/github/downloads/jayce-pm/LaunchDeck/total?label=Downloads&color=34C759)](https://github.com/jayce-pm/LaunchDeck/releases)
[![macOS](https://img.shields.io/badge/macOS-14.0%2B%20%7C%20Tahoe%2026%2B-000000?logo=apple&logoColor=white)](https://github.com/jayce-pm/LaunchDeck)
[![Swift](https://img.shields.io/badge/Swift-6.0%20Native-F05138?logo=swift&logoColor=white)](https://github.com/jayce-pm/LaunchDeck)
[![License](https://img.shields.io/badge/License-MIT-blue)](./LICENSE)

<br />

<img src="docs/images/preview-main.png" alt="LaunchDeck native macOS floating Launchpad replacement showing custom 6x4 app grid" width="880" />

</div>

---

## Why LaunchDeck?

Starting with **macOS Tahoe (macOS 26)**, Apple replaced the classic **Launchpad** with a new built-in **Apps** view. For everyday Mac users who relied on Launchpad for years, three major pain points immediately stand out:

- **No custom app ordering or pages**: Your muscle memory is broken—you can no longer drag icons into your preferred slots, group pages by workflow, or leave empty trailing slots on Page 1.
- **Cluttered with unused system apps**: Built-in utilities you rarely touch (Chess, Tips, Print Center, ColorSync Utility, etc.) crowd your daily apps with no built-in way to hide them.
- **No classic four-finger pinch & swipe feel**: Pinching with four fingers on the trackpad and swiping smoothly between custom pages used to be effortless.

**LaunchDeck** fixes all three. Built 100% natively with **Swift + AppKit + SwiftUI** (~1.5 MB download, zero Electron overhead), it stays silently resident in the background for instant launch whenever you pinch your trackpad.

---

## Comparison

| Feature | LaunchDeck | Built-in macOS Apps (Tahoe / 26+) | Classic Launchpad |
| :--- | :---: | :---: | :---: |
| Custom drag-and-drop ordering | ✅ 120fps floating drag | ❌ Locked order | ✅ Yes |
| Independent pages & empty trailing slots | ✅ Strictly isolated pages | ❌ Single scrolling list | ✅ Yes |
| One-click hide/unhide clutter apps | ✅ 5-column visibility grid | ❌ Not supported | ❌ Not supported |
| Four-finger trackpad pinch open/close | ✅ Native multitouch + sensitivity | ⚠️ Replaced | ✅ Yes |
| Two-finger 1:1 interactive page swipe | ✅ Rubber-band paging | ❌ Vertical only | ✅ Yes |
| Non-intrusive centered floating panel | ✅ Follows active mouse screen | ✅ Floating | ❌ Full-screen takeover |
| Instant search (English, Chinese & Pinyin) | ✅ Included | ⚠️ Basic | ⚠️ Basic |
| Auto-detect installed / removed apps | ✅ FSEvents live sync | ✅ Yes | ⚠️ Occasional resets |

---

## Key Features

- **120fps Custom Floating Drag & Drop**: Zero macOS `NSDraggingSession` lag or release stutter. Drag any app across pages via soft feathered edge-fade zones, `← / →` keys, or horizontal scroll without disturbing intermediate pages.
- **Strictly Independent Pages**: Leave empty space at the end of Page 1—later pages will never auto-pull forward, even when switching grid density (`6×4`, `7×4`, `8×5`).
- **Visual 5-Column App Visibility Grid**: Click the top-right gear icon to toggle any system or third-party app on or off with a single click. Common unused system utilities are neatly pre-hidden on first launch (and restorable anytime).

<div align="center">
  <img src="docs/images/preview-settings.png" alt="LaunchDeck 5-column app visibility grid for hiding and unhiding macOS apps" width="840" />
</div>

- **Four-Finger Trackpad Pinch & Hotkey Fallback**: Native `MultitouchSupport` pinch-in to open and pinch-out to close (with swipe-rejection filtering and 3 sensitivity levels), plus optional Carbon global hotkeys (`⌥ Option + Space`, `F4`, `⌃ Control + Space`).
- **Silent Resident & Privacy-First**: Optional LaunchAgent startup (`--background`), hidden menu bar & Dock icons by default, zero network calls, and local JSON storage at `~/Library/Application Support/LaunchDeck/state.json`.

---

## Installation

### Option 1: Download Release (Recommended)

1. Download `LaunchDeck-v1.0.0-arm64.zip` from [Releases](https://github.com/jayce-pm/LaunchDeck/releases).
2. Unzip and move `LaunchDeck.app` into `/Applications`.
3. Because this open-source build is ad-hoc signed, clear the quarantine attribute once before first launch:
   ```bash
   xattr -cr /Applications/LaunchDeck.app
   ```

### Option 2: Build from Source

Requires only macOS Command Line Tools (no full Xcode install needed):

```bash
git clone https://github.com/jayce-pm/LaunchDeck.git
cd LaunchDeck
./scripts/build_app.sh
open dist/LaunchDeck.app
```

---

## Tip: Disable macOS Built-in Pinch-to-Open Apps Gesture

To prevent the built-in macOS Apps panel from opening alongside LaunchDeck when pinching with four fingers, disable it in **System Settings → Trackpad → More Gestures**, or run:

```bash
defaults write com.apple.spotlight trackpadAppBrowseEnabled -bool false
defaults write com.apple.dock showLaunchpadGestureEnabled -int 0
killall Dock Spotlight
```

---

## License

[MIT License](./LICENSE)
