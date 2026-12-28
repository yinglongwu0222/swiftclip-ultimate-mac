# SwiftClip Architecture & Maintenance Guide

## Module Layout

SwiftClip splits cleanly into a platform-agnostic core library (`SwiftClipCore`, fully unit-tested with `swift test`) and the native macOS UI/runtime executable (`SwiftClip`):

```text
Sources/
├── SwiftClipCore/
│   ├── ClipModels.swift         # Value models, deterministic built-in category UUIDs, HotkeyConfig, ClipSettings
│   ├── ContentClassifier.swift  # SHA-256 hashing, URL/HEX/RGB detection, sensitive pasteboard type guard
│   ├── FuzzySearchEngine.swift  # Multi-token, CJK-ready, subsequence fuzzy scoring (< 1 ms for 1k items)
│   ├── Localization.swift       # Live EN / 简体中文 dictionary following macOS preferredLanguages
│   ├── ClipStorage.swift        # Atomic JSON store + content-addressed blobs/ + triple auto-cleanup + orphan blob GC
│   ├── TextTransforms.swift     # Instant text transforms (JSON, single-line, dedupe, URL) & dynamic {{date}} templates
│   └── ICloudSyncEngine.swift   # Conflict-free per-item iCloud Drive sync with NSFileCoordinator & CRDT merge
└── SwiftClip/
    ├── SwiftClipApp.swift       # @main NSApplicationDelegate, LSUIElement Menu Bar item & Settings window
    ├── AppStore.swift           # @MainActor state store coordinating monitor, hotkeys, Paste Queue, OCR & sync
    ├── ClipboardMonitor.swift   # Low-power 250ms changeCount watcher + background image/blob encoding
    ├── GlobalHotkeyManager.swift# Permission-free multi-slot Carbon RegisterEventHotKey listener (⌃C & ⌥⌘V)
    ├── ImageOCREngine.swift     # On-device Apple Silicon Vision VNRecognizeTextRequest (zh-Hans/zh-Hant/en-US)
    ├── PasteController.swift    # Pasteboard writer, suppression sync, Accessibility CGEvent ⌘V synthesis
    ├── SyncCoordinator.swift    # Serial sync queue, FSEvent directory watchers, debounced push/pull
    ├── ImageThumbnailCache.swift# Concurrent ImageIO CGImageSource thumbnail downsampler + NSCache
    ├── FloatingPanelController.swift # Non-activating NSPanel, IME-safe key monitor, HUD toast
    ├── ClipboardPanelView.swift # Native NSVisualEffectView Spotlight-style HUD + virtualized list + inspector
    ├── EditorModalsView.swift   # Inline modal overlays for creating/editing snippets and custom categories
    ├── SettingsView.swift       # Tabbed macOS Settings + inline Carbon hotkey recorder
    └── ThemeHelpers.swift       # NSVisualEffectView bridge, SF Symbol mappings, system color tokens
```

## Key Engineering Invariants

1. **Zero Focus Stealing**: `NonActivatingClipPanel` uses `[.nonactivatingPanel, .borderless, .fullSizeContentView]` with `canBecomeKey = true`, `canBecomeMain = false`, and `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]`. Calling `orderFrontRegardless()` + `makeKey()` allows instant typing without deactivating full-screen apps or switching macOS Spaces.
2. **IME Composition Safety**: `FloatingPanelController.handlePanelKeyDown` checks `(panel.firstResponder as? NSTextView)?.hasMarkedText()` before intercepting `Return`, `Tab`, `Esc`, or arrow keys so Chinese Pinyin / Japanese / Korean input methods commit candidates naturally.
3. **Conflict-Free iCloud Drive Sync**: Never store all items in a single shared JSON inside iCloud Drive. Storing each item in `items/<uuid>.json`, each category in `categories/<uuid>.json`, immutable blobs in `blobs/<sha256>.bin`, and per-device deletion logs in `tombstones/<deviceID>.json` guarantees zero multi-Mac write conflicts even when two Macs copy offline and reconnect simultaneously.
4. **Curation Protection**: `ClipStorage.pruneHistory` and `clearUncuratedHistory` never delete any item where `item.isFavorite || !item.categoryIDs.isEmpty`.
5. **macOS 14+ & CI Compatibility**: Target `macOS 14.0+` using standard AppKit/SwiftUI APIs so builds succeed identically on GitHub Actions `macos-15` runners and the latest local macOS SDKs.

## Common Developer Commands

```bash
swift test                 # Debug unit tests
swift test -c release      # Release unit tests
make app                   # Build arm64 dist/SwiftClip.app with generated .icns & ad-hoc signature
make dmg                   # Build dist/SwiftClip-<version>-arm64.dmg with SHA-256
make install               # Install to /Applications/SwiftClip.app
```
