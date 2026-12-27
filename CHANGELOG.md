# Changelog

All notable changes to **SwiftClip** are documented in this file.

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
