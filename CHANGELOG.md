# Changelog

All notable changes to **SwiftClip** are documented in this file.

## [1.3.1] — 2026-12-29

### Fixed & Improved
- **Stable Signing Requirement Across Updates**: Updated `scripts/build-app.sh` to sign ad-hoc builds with an explicit `--identifier` and stable designated requirement (`designated => identifier "dev.yinglongwu.swiftclip"`) instead of a volatile binary `cdhash`, plus optional `CODESIGN_IDENTITY` support — preventing macOS TCC from invalidating permissions on every update once authorized on v1.3.1+.
- **Full macOS 27 Permission Adaptation**:
  - Automatically adapts permission UI and guidance on macOS 27+ to Apple's renamed **`Privacy & Security → System & App Protection Override`** (`隐私与安全 → 系统与App保护覆盖`, explicitly distinguishing it from assistive-only **Accessibility / 无障碍** and guiding users to enable **Control Your Entire Mac and All Apps**).
  - Updated Settings deep-links (`com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility` with legacy fallback), added a 1-click **Reveal App** button in the permission banner, and added instant zero-delay permission re-checks on `NSApplication.didBecomeActiveNotification`.
  - Added runtime detection and 1-click System Settings shortcut for macOS 15.4+ **`Paste from Other Apps`** (`从其他App粘贴`).
- **Polished Active Update Experience**:
  - Menu Bar **Check for Updates…** now automatically focuses the **General** settings tab, presents a native actionable download dialog when a newer version is found, and uses longer, icon-matched floating toasts (info / success / warning) instead of a 1.15s green-checkmark-only toast.
  - Hardened `AppUpdateChecker` against trailing slashes in redirect URLs and added automatic `GET` fallback when proxies reject `HEAD` with HTTP `405`/`403`.

## [1.3.0] — 2026-12-29

### Added
- **On-Demand GitHub Update Checker (Opt-In, Zero Background Traffic)**:
  - Added a zero-dependency `AppUpdateChecker` using a single `HEAD` redirect check against GitHub `/releases/latest` (bypasses GitHub API rate limits, zero response body, strict `https://github.com` path whitelist, and only runs when you explicitly click).
  - Added **Software Update** card in **Settings → General** (displays current version, live check status, 1-click **Download vX.Y.Z…** button when newer, and direct **GitHub Releases** button) plus **Check for Updates…** in the right-click menu bar menu.
  - Full English / Simplified Chinese localization and unit test coverage (`AppUpdateCheckerTests`).

## [1.2.2] — 2026-12-28

### Improved
- **Exclusive Single-Bucket Move Semantics (Zero Category/Favorite Conflicts)**:
  - Moving an item to `Work`, `Life`, `Personal`, a custom category, or `★ Favorites` now **moves it cleanly out of its previous bucket** so one item never appears duplicated across multiple folders/Favorites.
  - All items in both `★ Favorites` and any category folder remain permanently protected from auto-cleanup and Delete All.
  - Existing legacy items that belonged to multiple buckets automatically heal on startup.
- **Hover-Follow Zoom & Multi-Line Content Expansion**:
  - Gliding the cursor over any row smoothly selects, elevates (`1.024×` spring lift with accent glow), enlarges typography (`12.5 pt → 14.5 pt`) and image thumbnails (`28 pt → 46 pt`), and expands truncated text up to 3 readable lines so you always see the exact target item before double-clicking.
  - Keyboard `↑/↓` cleanly hands off focus without fighting the mouse cursor.

## [1.2.1] — 2026-12-28

### Fixed
- **Rock-Solid Double-Click Auto-Input**:
  - Stopped `proxy.scrollTo(..., anchor: .center)` from jumping clicked rows out from under the mouse cursor on the 1st click of a double-click (scroll-to-selection now triggers exclusively on keyboard `↑/↓` navigation).
  - Removed whole-row `.draggable` interference (drag-to-category now initiates cleanly from each row's leading icon badge) and disabled `isMovableByWindowBackground` so double-clicks are never swallowed.
  - Moved double-click tracking into `AppStore` so SwiftUI view diffing never resets click timing state.
- **Hardened `CGEvent` Auto-Paste**: Switched to `CGEventSource(stateID: .combinedSessionState)` with `localEventsSuppressionInterval = 0.0` and explicit `kVK_Command` + `kVK_ANSI_V` down/up sequence posted to `.cghidEventTap` so macOS never drops `⌘V` immediately after a mouse double-click.

## [1.2.0] — 2026-12-28

### Added
- **Zero-Conflict Double-Click & Optional Single-Click Auto-Input**: Replaced SwiftUI double-tap gesture with native click-count / interval tracking so double-clicking never conflicts with drag-to-category and selects on 1st click with 0 ms latency; added **Double-Click / Single-Click to Input** selector in Settings → General.
- **Direct Unicode Typing (`⇧↩` / Context Menu)**: Synthesizes native CoreGraphics Unicode keystrokes (`CGEvent.keyboardSetUnicodeString`) for input fields that block `⌘V` pasting.
- **Right-Click Delete All (Keep Favorites) & Instant Undo (`⌘Z`)**: Added **Delete All (Keep Favorites)** and **Clear Category (Keep Favorites)** directly to row & category-pill context menus — favorites and curated categories are always protected, and accidental deletes can be undone immediately with `⌘Z`.
- **Hardened App Focus Restoration**: Always restores the previously active app with tuned 65 ms focus pacing for reliable auto-input into Chrome, WeChat, VS Code, Electron, and native apps, plus a clear Accessibility guidance toast when permission is not yet enabled.

## [1.1.1] — 2026-12-27

### Fixed
- **Zero-Flicker Categorization**: Fixed macOS context submenu flickering caused by `.popUpMenu` panel z-fighting (`NSPanel.level` moved cleanly to `.floating` strictly below system menus) and flattened context menu categories into direct 1-click toggles with no cascading submenu.
- **Compact Mode Layout**: Expanded compact single-column width (`480 pt`) and streamlined search placeholder so header controls never clip when the preview pane is hidden.

### Added
- **Inline Quick-Tag Bar (`⌘G` & Hover Tag Button)**: Click the inline `🏷️` tag icon on any row or press `⌘G` to open a zero-flicker inline category pill bar (supports `1–9` numeric toggling and multi-category selection in one pass).
- **Drag & Drop to Categorize**: Drag any clipboard row directly onto the top `★ Favorites`, `Work`, `Life`, `Personal`, or custom category pills to tag immediately.
- **Default Global Shortcut Changed to `⌃C`**: Faster one-hand invocation (`Control + C`, customizable in Settings).

## [1.1.0] — 2026-12-27

### Added
- **Triple-Guard Automatic Cleanup (Favorites & Categories Always Protected)**:
  - **Storage Quota Limit**: Automatically evicts oldest uncurated history & orphaned blobs when cache exceeds `100 MB / 250 MB / 500 MB (default) / 1 GB / 2 GB / Unlimited`.
  - **Age Auto-Expiry**: Optional auto-expiry of uncurated history older than `7 / 30 / 90 days` (`Never` by default).
  - **Live Storage Breakdown**: Settings now shows separate telemetry for **Uncurated Cache** vs **Protected Favorites & Categories**, plus a 1-click **Clean Up Now** button.
- **Expanded 5K Retina Image Limits**: Raised default local image capture cap to **50 MB** (`10 MB / 25 MB / 50 MB / 100 MB / Unlimited`) and default iCloud sync image cap to **25 MB** (`5 MB / 10 MB / 25 MB / 50 MB / Unlimited`).
- **Apple Silicon On-Device Vision OCR (`⌘R`)**: Background Neural Engine text recognition (`zh-Hans`, `zh-Hant`, `en-US`) automatically indexes text inside copied screenshots for instant search and 1-click OCR text copy/paste.
- **Sequential Paste Queue (`⌘J` / `⌥⌘V`)**: Queue items manually (`⌘J`) or enable **Auto-Queue Copies**, then press global hotkey **`⌥⌘V`** anywhere to paste queued items sequentially in FIFO order.
- **Smart Text Transforms**: 1-click transform & paste directly from Preview Inspector or context menu (Single Line, Trim, UPPERCASE/lowercase/Title Case, Pretty/Minify JSON, Deduplicate Lines, URL Encode/Decode).
- **Dynamic Snippet Templates**: Saved snippets automatically expand `{{date}}`, `{{time}}`, `{{datetime}}`, `{{weekday}}`, and `{{uuid}}` on paste.
- **Slash & Menu Content-Type Filters**: Filter clips by `/img`, `/link`, `/color`, `/file`, `/text` or via the compact header filter button.
- **Backwards-Compatible Settings Migration**: Seamlessly upgrades `v1.0.0` `settings.json` with new defaults; unit test suite expanded to 13 tests.

## [1.0.0] — 2026-12-27

### Added
- **Pure Native Apple Silicon Architecture**: Zero third-party dependencies, Swift 6 + AppKit + SwiftUI (`arm64` native binary 3.1 MB, DMG 2.0 MB, `LSUIElement` menu-bar native).
- **Non-Activating Floating HUD (`⇧⌘V`)**: Works seamlessly across all macOS Spaces and full-screen apps without stealing focus; supports Active Screen Center, Near Mouse Cursor, and Below Menu Bar positioning.
- **Instant Keyboard Workflow**: Auto-focused search with full macOS Pinyin/IME composition awareness, `↑/↓` navigation, `↩` auto-paste via Accessibility, `⌥↩` plain-text paste, `⌘1–⌘9` quick paste, `Tab`/`⇧Tab` category cycling, `⌘F` favorite toggle, `⌘N` reusable snippet composer, `⌘E` inline editing, `⌘O` link/file open, `⌘I` preview inspector toggle, `⌘⌫` delete.
- **Favorites & Custom Categories**: Built-in localized defaults (`Work / 工作`, `Life / 生活`, `Personal / 个人`) with deterministic cross-Mac UUIDs, plus unlimited custom categories (16 SF Symbols, 10 macOS system colors, dragless 1-click tagging in preview pane, ordering, and permanent protection from history pruning).
- **Rich Content Support**: Plain text, RTF/HTML rich text, auto-detected URLs, live HEX/RGB color swatches, ImageIO hardware-accelerated downsampled screenshots/images, and Finder file lists.
- **Conflict-Free iCloud Drive Sync**: Per-item atomic JSON + per-device tombstone journals + content-addressed immutable blobs coordinated via `NSFileCoordinator`, automatic `.icloud` download triggering, FSEvent directory watchers, and CRDT merge across Macs.
- **System-Following Bilingual Localization**: Automatic macOS language detection (`Follow System / 简体中文 / English`) with live instant switching.
- **Privacy Controls**: Concealed/transient pasteboard filtering for password managers, customizable ignored app bundle IDs, orphan blob garbage collection, and history retention limits.
- **Unit Test Suite & CI**: 9 XCTest suites verifying content classification, hotkeys, bilingual localization, multi-token/Chinese fuzzy search performance, deduplication/pruning/blob GC, and two-Mac iCloud sync merges.
