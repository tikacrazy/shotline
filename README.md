<p align="center"><img src="docs/icon.png" width="128" alt="Shotline icon" /></p>

<h1 align="center">Shotline</h1>
<p align="center"><b>Capture text from anywhere on your Mac screen.</b><br/>A tiny native menu bar app that turns any selected region, image, or QR code into text on your clipboard, free and open source.</p>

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

<p align="center"><img src="docs/screenshot.png" width="560" alt="Shotline selecting a region on screen with the copied-text notification at the top right" /></p>

## Why Shotline?

Sometimes text is right in front of you—in an image, a paused video, a scanned PDF, or an app that won't let you select it.

Press **⌃⌥T**, drag a box around it, and the text is on your clipboard in under a second. Everything runs on your Mac using Apple's Vision framework, written in plain Objective-C and AppKit.

## ✨ Features

- **Capture any region**: press **⌃⌥T**, drag across any window, video, or image, and release. Press `esc` to cancel.
- **Repeat last region**: press **⌃⌥⇧T** to re-OCR the same region without dragging again—handy for subtitles or slides.
- **On-device OCR with Vietnamese**: powered by Apple Vision (`VNRecognizeTextRequest`), supporting Vietnamese with diacritics, English, and dozens of other languages.
- **QR codes & barcodes**: if your selection contains a QR code or barcode, Shotline copies its payload; web links get an **Open Link** button.
- **No Screen Recording? Still works**: use **Read Text from Copied Image** or **Read Text from Image File…** (PNG, JPEG, HEIC, TIFF, or the first page of a PDF) from the menu bar without any permission.
- **Quick preview & edit**: a small notification shows how many characters were copied; click it to view or edit the captured text.
- **Customizable recognition**: keep original line breaks or join lines into paragraphs, toggle spelling correction, or prioritize a specific language.
- **7 languages**: English, Vietnamese, Spanish, French, German, Japanese and Simplified Chinese.

## 📋 Requirements

- macOS 14 Sonoma or later, on Apple Silicon or Intel
- **Screen Recording** permission, only if you want to capture regions directly from your screen. Reading from copied images or image files works without it.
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
4. Press **⌃⌥T**. The first time, Shotline asks for **Screen Recording** access: click **Open Settings**, turn on **Shotline**, and quit & reopen Shotline when prompted.

On first launch Shotline turns on **Launch at login** (you can turn this off in the menu or in Settings).

### Homebrew

```bash
brew tap tikacrazy/tap
brew trust tikacrazy/tap        # newer Homebrew versions ask you to trust third-party taps once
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
| `make test` | Run OCR and coordinate tests |
| `make version` | Print the current version |

## 🧭 Usage

| Key | Action |
|---|---|
| ⌃⌥T | Capture text from a screen region (customizable in Settings) |
| ⌃⌥⇧T | Capture the last region again |
| esc | Cancel selection |

You can also click the **text viewfinder icon** in the menu bar to read text from a copied image, open an image or PDF file, or re-copy your latest result.

## 🔒 Privacy

- Captured screenshots live **only in memory** while Vision recognizes the text, and are released immediately afterward. Shotline never writes images to disk, not even temporary files.
- **Screen Recording** permission is only used when you press the capture shortcut or choose **Capture Text** from the menu.
- Recognition runs 100% locally on your Mac. Nothing is uploaded.
- Its only network request is the optional daily update check to `api.github.com` for the latest Shotline release, without sending anything about you or your Mac. You can turn it off in Settings.

## 🗑 Uninstall

1. Choose **Quit** from the menu, then delete `/Applications/Shotline.app`.
2. Optionally remove Shotline from **System Settings → Privacy & Security → Screen Recording** and from **General → Login Items**.

## 🛠 Project structure

```
src/                  Objective-C sources
  AppDelegate.m       Menu bar menu, shortcuts, capture → OCR → clipboard flow
  TextRecognizer.m    On-device Vision OCR and barcode detection (no UI)
  ScreenCapturer.m    ScreenCaptureKit multi-display capture and permission helpers
  SelectionOverlay.m  Full-screen selection overlay per display
  ResultHUD.m         Nonactivating result notification and quick text editor
  SettingsWindowController.m  The Settings window
  HotkeyManager.m     Global shortcuts
  UpdateChecker.m     Daily check for a new GitHub release
Resources/            App icon and localizations
scripts/              Icon rendering, OCR/coordinate tests, and release scripts
build.sh, Makefile    Build without Xcode
```

## 🤝 Contributing

Issues and pull requests are welcome. The non-English translations other than Vietnamese were machine-assisted, so corrections from native speakers are very welcome.

To release a new version, add a section to `CHANGELOG.md` and run `scripts/release.sh 1.2.0 --publish`. It builds the app on your Mac, then pushes and creates the GitHub release (with the [GitHub CLI](https://cli.github.com)).

## 🧠 How it was built

Shotline was designed and tested by me, with an AI assistant writing much of the code.

Sister apps: [Taskline](https://github.com/tikacrazy/taskline), a Windows-style taskbar, [Menuline](https://github.com/tikacrazy/menuline), which hides the menu bar icons you don't need, [Crispline](https://github.com/tikacrazy/crispline), for sharp text on external displays, and [Clipline](https://github.com/tikacrazy/clipline), clipboard history for your Mac.

## ⭐ Support

Shotline is free. If it saves you from retyping text from an image, give the repo a ⭐, report bugs or share it with a friend. It really helps.

## 📄 License

[MIT](LICENSE) © 2026 Tika Crazy

<sub>Apple, Mac and macOS are trademarks of Apple Inc. Shotline is an independent project and is not affiliated with or endorsed by Apple.</sub>
