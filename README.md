<div align="center">

<img src="./assets/banner.svg" alt="SwiftClip — Minimalist Apple Silicon Clipboard Manager with iCloud Sync & Categories" width="100%" />

<br />

# SwiftClip

**Silky-smooth, minimalist native Apple Silicon clipboard manager — zero Electron bloat, instant `⌃C` invocation from any Space or full-screen app, Favorites, Custom Categories, and conflict-free iCloud Drive Sync.**

Menu-Bar Native (`LSUIElement`) · Pure Swift 6 + AppKit + SwiftUI · iCloud Drive Sync · Custom Categories (`Work` / `Life` / `Personal` / Custom) · Auto-Follow System Language (`EN` / `简体中文`)

<br />

[![Download DMG](https://img.shields.io/badge/⚡_Download_macOS_DMG-v1.3.1-0a84ff?style=for-the-badge&logo=apple&logoColor=white)](https://github.com/yinglongwu0222/swiftclip-ultimate-mac/releases/latest)
&nbsp;
[![Platform](https://img.shields.io/badge/Apple_Silicon-macOS_14%2B-0f172a?style=for-the-badge)](#)
&nbsp;
[![License](https://img.shields.io/badge/License-Non--Commercial_Open_Source-f59e0b?style=for-the-badge)](./LICENSE)

<br />

[简体中文文档](./README.zh-CN.md) ·
[🚀 Install](#-install) ·
[✨ Core Capabilities](#-core-capabilities) ·
[⌨️ Keyboard Mastery](#-keyboard-mastery) ·
[☁️ iCloud Sync Design](#-icloud-drive-sync) ·
[🏗️ Architecture](./MAINTENANCE.md) ·
[📝 Changelog](./CHANGELOG.md) ·
[⚖️ License](./LICENSE)

</div>

---

## 🎯 Why SwiftClip?

Most clipboard managers either feel heavy (Electron/web wrappers burning hundreds of megabytes of RAM), rip you out of full-screen apps when summoned, hide basic favorites/sync behind subscriptions, or bury efficiency under cluttered chrome.

**SwiftClip** is built from scratch in **pure Swift 6 + AppKit + SwiftUI** with **zero third-party dependencies**, engineered strictly around macOS design language and raw speed:

| Dimension | Typical Clipboard Apps | ⚡ SwiftClip |
| :--- | :--- | :--- |
| **Footprint & Speed** | Electron wrappers (150–300 MB RAM, sluggish launch) | **Native `arm64` binary (3.1 MB · 2.0 MB DMG · 0% idle CPU · < 8 ms summon)** |
| **Anywhere Invocation** | Steals app focus or exits full-screen Spaces | **True `.nonactivatingPanel` floating HUD — works over every Space & full-screen app** |
| **Curation & Efficiency** | Flat history or rigid paid pinboards | **1-key Favorites (`⌘F`), built-in `Work / Life / Personal` + unlimited Custom Categories** |
| **Multi-Mac Sync** | Paid proprietary servers or fragile single-file sync | **Built-in conflict-free iCloud Drive Sync (per-item atomic JSON + CRDT merge + content-addressed blobs)** |
| **Bilingual & IME Native** | English-only or broken Pinyin Enter interception | **Auto-follows macOS system language (`EN` / `简体中文`) + native Pinyin IME composition awareness** |
| **Privacy & Trust** | Closed source, telemetry, captures passwords | **100% open source · skips 1Password / Apple Passwords / Bitwarden concealed pasteboard types** |

---

## 🚀 Install

Requires an **Apple Silicon Mac** (M1 / M2 / M3 / M4+) running **macOS 14 Sonoma or later**.

### Option 1: Prebuilt DMG *(Recommended)*
1. Download `SwiftClip-1.3.1-arm64.dmg` from [GitHub Releases](https://github.com/yinglongwu0222/swiftclip-ultimate-mac/releases/latest).
2. Open the DMG and drag **SwiftClip** into **Applications**.
3. Launch **SwiftClip** from Applications or Spotlight — it lives cleanly in your macOS Menu Bar.
4. Press **`⌃C`** *(Control + C)* anywhere to summon the clipboard HUD.
5. *(Optional for 1-keystroke instant paste)* Click **Enable Auto-Paste** in the footer bar or open **Settings → General → Grant Access**:
   - **macOS 27+**: Apple renamed Accessibility to **`System Settings → Privacy & Security → System & App Protection Override`** *(not the assistive-only "Accessibility" pane)*. Click **`+`** to add `/Applications/SwiftClip.app` (use **Reveal App** to locate it quickly) and enable **Control Your Entire Mac and All Apps**.
   - **macOS 14–26**: Enable SwiftClip under **`System Settings → Privacy & Security → Accessibility`**.
   - *(macOS 15.4+)* You can also set SwiftClip to **Always Allow** under **`Privacy & Security → Paste from Other Apps`** so background clipboard capture never interrupts you.
   - Without auto-paste permission, SwiftClip still works seamlessly in Copy-Only mode with an instant floating HUD toast.

> Release bundles use ad-hoc signing bound to a stable bundle-identifier designated requirement (so permissions persist across future updates once authorized on v1.3.1+, or sign with your own `CODESIGN_IDENTITY`). If macOS Gatekeeper warns on first launch, you can inspect the full source and compile locally in seconds below.

### Option 2: Build & Install Locally from Source

```bash
git clone https://github.com/yinglongwu0222/swiftclip-ultimate-mac.git
cd swiftclip-ultimate-mac
swift test
make install
open /Applications/SwiftClip.app
```

---

## ✨ Core Capabilities

- **Instant Floating HUD (`⌃C`)**: Non-activating translucent macOS vibrancy panel (`NSVisualEffectView`) that appears over any window, Space, or full-screen app without stealing focus. Choose **Active Screen Center**, **Near Mouse Cursor**, or **Below Menu Bar**.
- **Rich Content Recognition**: Captures **Plain Text**, **Rich Text (RTF/HTML)**, **URLs** (with 1-key `⌘O` open), **CSS/HEX/RGB Colors** (live color swatch + RGB preview), **Images / Screenshots** (hardware-accelerated ImageIO downsampled thumbnails for locked 120Hz ProMotion scrolling), and **Finder Files** (with native file icons & `⌘O` Reveal in Finder).
- **Favorites & Custom Categories**:
  - Built-in **All**, **★ Favorites**, **Work / 工作**, **Life / 生活**, and **Personal / 个人** categories — automatically localized when system language switches.
  - Create unlimited custom categories with custom names, **16 SF Symbols**, and **10 native macOS accent colors**.
  - Tag items effortlessly in **3 ways**: click the inline **🏷️ Tag icon** (or press **`⌘G`** + `1–9`), **drag & drop** any clip onto a category pill at the top, or 1-click directly in the Preview Inspector / context menu.
  - Favorited and categorized items are **permanently protected** from history retention pruning.
- **Reusable Snippets (`⌘N`)**: Create and edit reusable text templates (email signatures, addresses, CLI commands, AI prompts) directly into Favorites or any category.
- **Sub-Millisecond Bilingual Fuzzy Search**: Multi-token search across title, content, URLs, filenames, source apps, and category names (e.g. `work invoice`, `工作 发票`, or subsequence `scg` → `SwiftClipGuide`) with full macOS Pinyin IME composition safety.
- **On-Device Apple Silicon Image OCR (`⌘R`)**: Automatically runs macOS Vision Neural Engine OCR (`zh-Hans`, `zh-Hant`, `en-US`) in the background on every copied screenshot — search screenshots directly by the text inside them and extract/copy recognized text in one click (100% offline).
- **Sequential Paste Queue (`⌘J` / `⌥⌘V`)**: Queue multiple items (or turn on **Auto-Queue Copies**), then tap **`⌥⌘V`** in any app to paste items #1, #2, #3 in exact FIFO order without reopening the HUD.
- **Smart Text Transforms**: 1-click transform & paste on any text clip — Join to Single Line, Pretty/Minify JSON, UPPERCASE/lowercase/Title Case, Deduplicate Lines, Trim Whitespace, URL Encode/Decode.
- **Dynamic Snippet Templates**: Saved snippets auto-expand `{{date}}`, `{{time}}`, `{{datetime}}`, `{{weekday}}`, and `{{uuid}}` on paste.
- **Triple-Guard Auto-Cleanup & Expanded 5K Image Caps**: Automatically prunes oldest **uncurated** items by **Count** (`100–2000`, default `500`), **Storage Quota** (`100 MB–2 GB / Unlimited`, default `500 MB`), and optional **Age** (`7d / 30d / 90d / Never`) — **Favorited and Categorized items are NEVER auto-deleted**. Supports up to **50 MB / Unlimited** local 5K Retina screenshots and **5–50 MB / Unlimited** (default `25 MB`) iCloud sync blobs.
- **Slash Type Filters**: Type `/img`, `/link`, `/color`, `/file`, or `/text` inside search (or use the compact filter menu) to isolate specific clip types instantly.
- **Privacy First**: Automatically ignores `org.nspasteboard.ConcealedType` / `TransientType` / `AutoGeneratedType` plus configurable **Ignored Apps** (defaults include Apple Passwords, Keychain Access, 1Password, Bitwarden, KeePassXC, LastPass).
- **Native Bilingual UI & Login Item**: Follows macOS system language automatically (`Follow System / 简体中文 / English`) with live instant switching and native **Launch at Login** (`SMAppService.mainApp`).

---

## ⌨️ Keyboard Mastery

Everything in SwiftClip is designed so your hands never leave the keyboard:

| Shortcut | Action |
| :--- | :--- |
| **`⌃C`** *(customizable)* | Summon / Dismiss SwiftClip from any app or full-screen Space |
| **Type immediately** | Instant fuzzy search (supports English, Chinese, multi-word, and subsequences) |
| **`↑` / `↓`** | Move selection up / down |
| **`↩` (Return) / Double-Click** | Paste selected item directly into active input field (switchable to **Single-Click** in Settings) |
| **`⌥↩` (Option + Return)** | Paste as **Plain Text** (strips RTF/HTML formatting) |
| **`⇧↩` (Shift + Return)** | **Type Directly** via native Unicode keystrokes (works even in input boxes that block `⌘V`) |
| **`⌘1` – `⌘9`** | Instant Quick-Paste items #1 through #9 |
| **`⌘C`** | Copy selected item to clipboard only (no auto-paste) |
| **`Tab` / `⇧Tab`** *(or `⌘←`/`⌘→`)* | Cycle Categories (`All → Favorites → Work → Life → Personal → …`) |
| **`⌘F`** | Toggle **Favorite** on selected item |
| **`⌘G`** *(then `1–9`)* | Open inline **Quick-Categorize Bar** to toggle categories instantly |
| **`⌘J`** | Add / Remove selected item in **Sequential Paste Queue** |
| **`⌥⌘V`** *(global, customizable)* | Pop & Paste next item from **Sequential Paste Queue** in any app |
| **`⌘R`** | Extract & Copy **OCR Text** from selected screenshot / image |
| **`⌘N`** | Create a new reusable snippet (supports `{{date}}`, `{{time}}`, `{{datetime}}`, `{{weekday}}`, `{{uuid}}`) |
| **`⌘E`** | Edit title, text, or categories of selected item |
| **`⌘O`** | Open selected URL in browser or Reveal selected File in Finder |
| **`⌘I`** | Toggle right-side Preview Inspector |
| **`⌘⌫`** | Delete selected item (right-click any item or `All` pill for **Delete All — Keep Favorites**, plus **`⌘Z`** instant Undo) |
| **`⌘,`** | Open SwiftClip Settings |
| **`Esc`** | Clear search query first, then dismiss panel |

---

## ☁️ iCloud Drive Sync

SwiftClip includes a zero-config, **conflict-free iCloud Drive Sync Engine** (`~/Library/Mobile Documents/com~apple~CloudDocs/SwiftClip`):

- **Zero Paid Developer Account Needed**: Works out-of-the-box for self-compiled & open-source macOS builds on every Mac signed into the same Apple ID.
- **Conflict-Free Per-Record Layout**:
  - `items/<uuid>.json` — atomic per-item records written via `NSFileCoordinator`
  - `categories/<uuid>.json` — deterministic built-in UUIDs prevent duplicate `Work`/`Life`/`Personal` across Macs
  - `tombstones/<deviceID>.json` — per-device deletion journals propagate deletions cleanly
  - `blobs/<sha256>.bin` — immutable content-addressed binary blobs (images/RTF) with configurable size cap
- **Smart CRDT Merge**: Independently copying the same text on two Macs merges cleanly into one entry — preserving favorites and combining category tags.
- **Flexible Sync Scope**: Sync **All History & Favorites** or switch to **Favorites & Categorized Only** for strict privacy.

---

## ⚖️ License

Distributed under the **Non-Commercial Open Source License** — free to use, study, modify, and share for personal, educational, and non-commercial purposes. See [LICENSE](./LICENSE) for full terms.
