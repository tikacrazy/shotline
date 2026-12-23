<p align="center"><img src="docs/icon.png" width="128" alt="Shotline icon" /></p>

<h1 align="center">Shotline</h1>
<p align="center"><b>Quick screenshots for your Mac, with on-device Vietnamese OCR and zero uploads.</b><br/>A tiny native menu bar app to capture, annotate, redact, pin, or extract text—free and open source.</p>

<p align="center">
  <a href="../../releases/latest"><b>⬇️ Download</b></a> ·
  <a href="https://tikacrazy.github.io/shotline/">🌐 Website</a> ·
  <a href="../../issues">🐛 Report a bug</a> ·
  <a href="../../issues">💡 Request a feature</a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/version-1.0.0-7C3AED?style=flat-square" alt="version 1.0.0" />
  <img src="https://img.shields.io/badge/macOS-14%2B-111827?style=flat-square&logo=apple" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Apple%20Silicon%20%2B%20Intel-universal-0EA5E9?style=flat-square" alt="Universal" />
  <img src="https://img.shields.io/badge/license-MIT-22C55E?style=flat-square" alt="MIT license" />
</p>

<p align="center"><img src="docs/screenshot.png" width="560" alt="Shotline editor with a red rectangle, a pixelated API key, a blurred password, and the toolbars" /></p>

## Why Shotline?

Many screenshot tools offer a one-click upload that turns your screenshot into a public link, and links like that can be found by people you never shared them with.

Shotline gives you a fast workflow that never leaves your Mac—press **⇧⌘2**, drag or click a window, draw an arrow or redact a token, then copy, save, pin, or extract text—with **no uploads** and **no temporary files on disk**:

- **Zero uploads**: no cloud button, no public links, no network access except the optional daily GitHub update check.
- **True pixel redaction**: the Pixelate tool destroys underlying pixels in large blocks so sensitive text cannot be recovered. The Blur tool looks softer and throws away the same detail, so it can't be sharpened back.
- **On-device OCR with Vietnamese**: powered by Apple Vision (`VNRecognizeTextRequest`), with Vietnamese diacritics and QR/barcode reading.
- **Floating pins**: pin any screenshot above all windows, zoom, change opacity, or OCR it later.

## ✨ Features

- **Instant capture (`⇧⌘2`)**: drag any region, hover & click a window to select it, or press **⌘A** for the full screen. Also supports **Capture Full Screen** and **Capture After 3 Seconds** from the menu bar.
- **Inline editor**: resize with 8 handles or arrow keys (1 pt, `⇧` + arrow for 10 pt), draw **Arrows** (`A`), **Lines** (`L`, hold `⇧` for 45°), **Rectangles** (`R`, hold `⇧` for square), **Pixelate** (`B`), **Blur** (`U`, the size dots set how strong), **Freehand Pen** (`P`), **Highlighter** (`M`, hold `⇧` for straight line), **Text** (`T`, with Vietnamese IME and double-click to edit), and **Step Numbers** (`N`), with 6 colors, 3 stroke/font sizes, drag-to-move, and `⌘Z` / `⇧⌘Z` undo/redo.
- **Direct text capture (`⌥⌘T` & `⌃⌥⇧T`)**: drag a region to copy recognized text straight to your clipboard without opening the editor, or repeat the last text region.
- **QR codes & barcodes**: copies the payload automatically, with an **Open Link** button for URLs.
- **Read from copied image or file**: works without Screen Recording permission (PNG, JPEG, HEIC, TIFF, first page of PDF).
- **Floating pins (`⌘P`)**: pin multiple screenshots on screen, drag, scroll/pinch to zoom (25–400%), right-click for Copy, Save, OCR, or Opacity (100/75/50%), double-click to close.
- **Smart saving**: defaults to your macOS screenshot folder (`com.apple.screencapture`) or `~/Desktop`, writes at full Retina pixel resolution with accurate 144 DPI metadata, never overwrites existing files.
- **7 languages**: English, Vietnamese, Spanish, French, German, Japanese and Simplified Chinese.

## 📋 Requirements

- macOS 14 Sonoma or later, on Apple Silicon or Intel
- **Screen Recording** permission to capture regions from your screen. Reading from copied images or image files works without it.
- Note: on macOS 15 Sequoia and later, macOS periodically asks you to confirm that you still want to allow Screen Recording for third-party apps. This is a system behavior.
- To build from source: Xcode Command Line Tools (`xcode-select --install`)

## 🚀 Installation

### Download (recommended)

1. Download `Shotline-x.y.z.zip` from the [latest release](../../releases/latest) and unzip it.
2. Move **Shotline.app** to your **Applications** folder.
3. Open it. Shotline is free and not notarized by Apple, so the first time macOS may say it can't verify the developer. Go to **System Settings → Privacy & Security** and click **Open Anyway**, or run:
   ```bash
   xattr -dr com.apple.quarantine /Applications/Shotline.app
   ```
   Stuck? The [step-by-step guide](https://github.com/tikacrazy/tikacrazy/blob/main/help/install-mac-apps.md) ([Tiếng Việt](https://github.com/tikacrazy/tikacrazy/blob/main/help/install-mac-apps.vi.md)) explains every message macOS shows, and why it may ask for your password.
4. Press **⇧⌘2** or **⌥⌘T**. The first time, Shotline asks for **Screen Recording** access: click **Open Settings**, turn on **Shotline**, and click **Quit & Reopen**.

### Switching from Lightshot

Shotline uses **⇧⌘2** by default so it can run side-by-side with Lightshot (`⇧⌘9`). If you want Shotline to use **⇧⌘9** instead:

1. Open Lightshot's **Preferences → Hotkeys** and disable or change its `⇧⌘9` shortcut (or quit/uninstall Lightshot).
2. Open **Shotline → Settings… → Shortcuts** and choose **⇧⌘9** for *Capture screenshot*.

### Homebrew

```bash
brew tap tikacrazy/tap
brew trust tikacrazy/tap
brew install --cask shotline
```

### Build from source

```bash
git clone https://github.com/tikacrazy/shotline.git
cd shotline
make install      # builds a universal app and installs it to /Applications
```

| Command | What it does |
|---|---|
| `make` | Build `build/Shotline.app` |
| `make run` | Build and launch from the build folder |
| `make install` / `make uninstall` | Install to or remove from `/Applications` |
| `make dist` | Build a release zip in `dist/` |
| `make test` | Run OCR, coordinate, export, redaction, and annotation tests |
| `make version` | Print the current version |

## 🧭 Usage

### Overlay & Editor

| Key | Action |
|---|---|
| `⇧⌘2` | Capture screenshot (drag region, or hover & click a window) |
| `⌥⌘T` | Capture text directly to clipboard |
| `⌃⌥⇧T` | Capture the last text region again |
| `⌘A` | Select entire screen (before dragging) |
| `A` / `L` / `R` / `B` / `U` | Arrow / Line (`⇧` 45°) / Rectangle (`⇧` square) / Pixelate / Blur |
| `P` / `M` / `T` / `N` | Pen / Highlighter (`⇧` horizontal) / Text / Step Number |
| `⌘Z` / `⇧⌘Z` | Undo / Redo |
| `⌫` | Delete selected annotation |
| `↑ ↓ ← →` | Nudge frame by 1 pt (`⇧` for 10 pt) |
| `⌘C` / `↩` / double-click | Copy image (with annotations) and close |
| `⌘S` | Save image (with annotations) and close |
| `⌘T` | Extract text from raw region (without annotations) |
| `⌘P` | Pin floating image on screen |
| `esc` | Cancel |

### Pinned images

- **Drag** to move, **scroll or pinch** to zoom (25–400%), **double-click** to close.
- **Right-click** for Copy, Save…, Capture Text, Opacity (100% / 75% / 50%), Close, or Close All Pinned Images.

## 🔒 Privacy

- **No uploads**: Shotline has no upload or sharing feature.
- **In-memory only**: captured images stay in RAM and are written to disk **only** when you click **Save**. No temporary files or screenshot history are stored on disk.
- **Local OCR**: text and barcode recognition runs 100% on your Mac using Apple Vision.
- Its only network request is the optional daily update check to `api.github.com` for the latest Shotline release. You can turn it off in Settings.

## 🗑 Uninstall

1. Choose **Quit** from the menu, then delete `/Applications/Shotline.app`.
2. Optionally remove Shotline from **System Settings → Privacy & Security → Screen Recording** and from **General → Login Items**.

## 🛠 Project structure

```
src/                  Objective-C sources
  AppDelegate.m       Menu bar menu, shortcuts, capture/OCR/save/pin orchestration
  Annotations/        SLAnnotation, Arrow, Line, Rect, Pixelate, Blur, SLAnnotationDocument
  EditorView.m        Interactive frame, handles, drawing, undo/redo
  EditorToolbar.m     Horizontal action bar & vertical drawing palette
  PinWindow.m         Floating always-on-top pinned image panels
  ImageExporter.m     PNG/JPEG encoding with DPI metadata, pasteboard, smart naming
  TextRecognizer.m    On-device Vision OCR and barcode detection
  ScreenCapturer.m    ScreenCaptureKit multi-display & window capture
  SelectionOverlay.m  Shared overlay for screenshot and text capture modes
  ResultHUD.m         Nonactivating result & saved-file notification
  SettingsWindowController.m  The Settings window
Resources/            App icon and localizations (7 languages)
scripts/              Icon rendering, automated tests, and release scripts
build.sh, Makefile    Build without Xcode
```

## 🧠 How it was built

Shotline was designed and tested by me, with an AI assistant writing much of the code.

Sister apps: [Taskline](https://github.com/tikacrazy/taskline), a Windows-style taskbar, [Menuline](https://github.com/tikacrazy/menuline), which hides the menu bar icons you don't need, [Crispline](https://github.com/tikacrazy/crispline), for sharp text on external displays, and [Clipline](https://github.com/tikacrazy/clipline), clipboard history for your Mac.

## ⭐ Support

Shotline is free. If it replaces your screenshot tool, give the repo a ⭐, report bugs or share it with a friend.

## 📄 License

[MIT](LICENSE) © 2026 Tika Crazy

<sub>Apple, Mac and macOS are trademarks of Apple Inc. Shotline is an independent project and is not affiliated with or endorsed by Apple.</sub>
