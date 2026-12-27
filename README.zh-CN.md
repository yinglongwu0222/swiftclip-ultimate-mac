<div align="center">

<img src="./assets/banner.svg" alt="SwiftClip — Apple Silicon 极简原生剪贴板工具" width="100%" />

<br />

# SwiftClip

**专为苹果 M 芯片打造的极简原生剪贴板效率软件 —— 零 Electron 臃肿、任意界面与全屏应用内 `⇧⌘V` 毫秒级呼出、支持常用收藏、自定义分类（工作 / 生活 / 个人等）与无冲突 iCloud 云盘同步。**

菜单栏原生常驻 (`LSUIElement`) · 纯 Swift 6 + AppKit + SwiftUI · iCloud 云盘多机同步 · 自定义分类与收藏 · 跟随系统语言（中英双语）

<br />

[![下载 DMG](https://img.shields.io/badge/⚡_下载_macOS_DMG-v1.0.0-0a84ff?style=for-the-badge&logo=apple&logoColor=white)](https://github.com/yinglongwu0222/swiftclip-ultimate-mac/releases/latest)
&nbsp;
[![适用平台](https://img.shields.io/badge/Apple_Silicon-macOS_14%2B-0f172a?style=for-the-badge)](#)
&nbsp;
[![开源协议](https://img.shields.io/badge/开源协议-个人非商用开源-f59e0b?style=for-the-badge)](./LICENSE)

<br />

[English README](./README.md) ·
[🚀 安装使用](#-安装使用) ·
[✨ 核心特性](#-核心特性) ·
[⌨️ 效率快捷键](#-效率快捷键) ·
[☁️ iCloud 同步原理](#-icloud-云盘同步) ·
[🏗️ 架构说明](./MAINTENANCE.md) ·
[📝 更新日志](./CHANGELOG.md) ·
[⚖️ 协议](./LICENSE)

</div>

---

## 🎯 为什么做 SwiftClip？

很多 Mac 剪贴板软件要么是吃掉数百 MB 内存的 Electron 套壳、在全屏软件里呼出会强制切桌面，要么把收藏、分类、云同步锁在昂贵的订阅制里，界面还越来越繁杂。

**SwiftClip** 使用 **100% 纯原生 Swift 6 + AppKit + SwiftUI** 打造，**零第三方依赖包**，一切设计只为效率与顺滑：

| 维度 | 常见剪贴板软件 | ⚡ SwiftClip |
| :--- | :--- | :--- |
| **体积与流畅度** | Electron / 跨平台套壳（150–300 MB 内存，滚动掉帧） | **原生 `arm64` 二进制（3.1 MB · DMG 仅 2.0 MB · 闲时 0% CPU · 热呼出 < 8 ms）** |
| **任意界面呼出** | 抢占前台焦点、打断全屏应用或自动跳桌面 | **原生 `.nonactivatingPanel` 悬浮浮窗 —— 跨所有桌面空间与全屏应用瞬间呼出** |
| **收藏与分类** | 只有平铺历史或付费才能分组 | **`⌘F` 一键收藏，内置「工作 / 生活 / 个人」+ 无限自定义图标/颜色分类** |
| **多台 Mac 同步** | 收费订阅服务器或单文件冲突丢数据 | **原生 iCloud 云盘无冲突同步（按条原子文件 + CRDT 合并 + 内容寻址图片块）** |
| **系统设计 & 双语** | 全英文或中文拼音输入法回车误触发 | **严格遵循 macOS 系统视觉与语言（自动中/英切换），深度适配中文拼音输入法候选态** |
| **隐私安全** | 闭源黑盒、误存密码管理器内容 | **100% 开源 · 自动跳过 1Password / 系统密码 / Bitwarden 等敏感剪贴板类型** |

---

## 🚀 安装使用

适用于 **Apple Silicon Mac**（M1 / M2 / M3 / M4 及以上），系统要求 **macOS 14 Sonoma 或更高版本**。

### 方式一：下载 DMG 直接安装 *（推荐）*
1. 前往 [GitHub Releases](https://github.com/yinglongwu0222/swiftclip-ultimate-mac/releases/latest) 下载 `SwiftClip-1.0.0-arm64.dmg`。
2. 打开 DMG，将 **SwiftClip** 拖入 **应用程序（Applications）**。
3. 启动 **SwiftClip**，图标会安静常驻在右上角菜单栏（不占程序坞）。
4. 在任意应用中按下 **`⇧⌘V`** 即可瞬间呼出剪贴板浮窗。
5. *（可选 · 开启一键自动粘贴）* 点击浮窗底部的 **开启自动粘贴** 或前往 **设置 → 通用 → 前往开启**，在 `系统设置 → 隐私与安全性 → 辅助功能` 中勾选 SwiftClip 即可（无需重启，实时生效）。未开启时依然可无缝复制并弹出轻量提示。

> 开源构建采用本地 ad-hoc 签名。若首次打开遇到系统提示，你也可以在下方直接从源码秒级编译安装。

### 方式二：源码编译并安装到本机

```bash
git clone https://github.com/yinglongwu0222/swiftclip-ultimate-mac.git
cd swiftclip-ultimate-mac
swift test
make install
open /Applications/SwiftClip.app
```

---

## ✨ 核心特性

- **任意界面极速呼出（`⇧⌘V`）**：基于 `NSVisualEffectView` 原生毛玻璃悬浮面板，支持**当前屏幕居中**、**跟随鼠标光标**、**菜单栏下方**三种位置模式，绝不破坏全屏状态。
- **全类型智能识别**：支持**纯文本**、**富文本（RTF/HTML）**、**网址链接**（`⌘O` 一键浏览器打开）、**颜色值（HEX/RGB）**（实时色块预览）、**图片与截图**（ImageIO 硬件加速缩略图缓存，百张高清图滚动依然丝滑）、**访达文件**（`⌘O` 访达定位）。
- **常用收藏 & 自定义分类**：
  - 顶部极简胶囊标签栏：**全部** · **★ 收藏** · **工作** · **生活** · **个人** · **`+` 新建分类**。
  - 支持自由新建、重命名、排序、删除自定义分类，提供 **16 款 SF Symbols 图标**与 **10 种 macOS 系统色**。
  - 右侧预览栏支持**一键打标/取消分类**与**一键收藏**，操作零弹窗阻断。
  - **已收藏**与**已分类**内容永久受保护，不受历史记录上限清理影响。
- **自定义常用片段（`⌘N`）**：随时手动录入高频复用内容（常用邮箱、收货地址、开票抬头、常用命令、AI 提示词），直接归类收藏。
- **毫秒级中英模糊搜索**：支持多关键词组合搜索（如 `工作 发票`、`github api`）、字母子序列模糊匹配，同时检索标题、正文、文件名、来源应用与分类名；完整兼容中文拼音输入法组合态，打字选词绝不误触粘贴。
- **隐私保护**：自动跳过 `org.nspasteboard.ConcealedType` / `TransientType` 等密码管理器受保护内容，并支持自定义忽略应用列表（默认屏蔽 Apple 密码、钥匙串访问、1Password、Bitwarden、KeePassXC 等）。
- **跟随系统语言 & 开机自启**：默认跟随 macOS 系统语言自动呈现**简体中文 / English**，也可在设置中一键即时切换；支持原生 `SMAppService` 开机自启。

---

## ⌨️ 效率快捷键

双手不离键盘，全程毫秒级完成检索与粘贴：

| 快捷键 | 功能 |
| :--- | :--- |
| **`⇧⌘V`** *（支持自定义）* | 在任意软件、全屏界面或桌面瞬间呼出 / 隐藏 SwiftClip |
| **直接打字** | 立即实时模糊搜索（支持中文、英文、多词、分类名与应用名） |
| **`↑` / `↓`** | 上下选择剪贴板条目 |
| **`↩`（回车）** | 立即粘贴到当前光标处 |
| **`⌥↩`（Option + 回车）** | **纯文本粘贴**（自动去除网页/文档格式） |
| **`⌘1` – `⌘9`** | 瞬间快贴当前列表第 1–9 项 |
| **`⌘C`** | 仅复制到系统剪贴板（不自动触发粘贴） |
| **`Tab` / `⇧Tab`** *（或 `⌘←`/`⌘→`）* | 极速循环切换分类（全部 → 收藏 → 工作 → 生活 → 个人 → …） |
| **`⌘F`** | 一键收藏 / 取消收藏当前选中内容 |
| **`⌘N`** | 新建一条常用自定义片段 |
| **`⌘E`** | 编辑当前条目的标题、正文或所属分类 |
| **`⌘O`** | 打开选中链接 / 在访达中定位选中文件 |
| **`⌘I`** | 显示或隐藏右侧详情预览栏 |
| **`⌘⌫`** | 删除当前选中条目 |
| **`⌘,`** | 打开设置窗口 |
| **`Esc`** | 有搜索词时先清空搜索框，再次按下立即关闭浮窗 |

---

## ☁️ iCloud 云盘同步

SwiftClip 内置零配置、**无冲突 iCloud 云盘同步引擎**（同步目录：`~/Library/Mobile Documents/com~apple~CloudDocs/SwiftClip`）：

- **开箱即用**：同一 Apple ID 下的多台 Mac 无需付费开发者证书即可自动同步。
- **按条隔离无冲突设计**：
  - `items/<uuid>.json` —— 每条剪贴板记录独立原子写入，全程经由 `NSFileCoordinator` 协同，杜绝多机同时写入导致的冲突副本；
  - `categories/<uuid>.json` —— 内置「工作 / 生活 / 个人」使用确定性 UUID，多台 Mac 首次同步自动合一不重复；
  - `tombstones/<deviceID>.json` —— 按设备记录删除墓碑日志，跨机同步删除干净可靠；
  - `blobs/<sha256>.bin` —— 图片与富文本按内容哈希去重存储，支持自定义单张图片同步大小上限。
- **智能 CRDT 合并**：两台 Mac 独立复制了相同内容时自动合并为一条，同时保留双端的收藏状态与分类标签。
- **同步范围可选**：可在设置中选择**同步全部历史与收藏**，或切换为**仅同步收藏与已分类内容**。

---

## ⚖️ 开源协议

本项目遵循**个人非商用开源协议（Non-Commercial Open Source License）**，欢迎个人学习、使用、修改与分享，禁止用于任何商业售卖或打包收费。完整条款请参阅 [LICENSE](./LICENSE)。
