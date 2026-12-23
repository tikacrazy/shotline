# Changelog

All notable changes to Shotline are documented here.
The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.2.0] - 2026-12-23

### Added
- **Blur** tool (`U`): drag over anything to blur it. The three size dots set how strong the blur is. Like Pixelate, it throws the detail away, so the text can't be sharpened back.

### Fixed
- Copying is instant: the overlay no longer freezes while the image is compressed and a sound starts, which was most noticeable with big areas and Bluetooth speakers.
- Settings → How to Use no longer lists the old ⌃⌥S and ⌃⌥T shortcuts. The current ones are under Shortcuts.

### Removed
- The "Tink" sound after a capture, and its switch in Settings.

## [1.1.2] - 2026-12-15

### Changed
- New default shortcuts: **⇧⌘2** to take a screenshot and **⌥⌘T** to copy text, because ⌃⌥S and ⌃⌥T are Taskline's shortcuts. If you picked a shortcut yourself, it stays. The old keys can still be chosen in Settings → Shortcuts.

## [1.1.1] - 2026-12-15

### Fixed
- Settings: when the window is scrolled, rows no longer slide under the close and minimize buttons, and the window opens at the top.

### Changed
- The Settings window shows only the close button; minimize and zoom did nothing useful there.
- The README and website describe Shotline in its own words.

## [1.1.0] - 2026-12-15

### Added
- Four new drawing tools in the editor: **Freehand Pen** (`P`), **Highlighter** (`M`, with `⇧` horizontal line and multiply blend), **Text** (`T`, with contrast outline, Vietnamese IME support, and double-click to edit), and **Step Numbers** (`N`, auto-incrementing 1, 2, 3…).
- Drag any selected annotation to move it (with undo/redo).

## [1.0.1] - 2026-12-15

### Added
- F13 can be picked as the screenshot shortcut (the Print Screen key on some keyboards).

### Changed
- Windows under the pointer and the selected drawing tool are highlighted in blue, which is easier to see.

## [1.0.0] - 2026-12-15

First public release (expanded from the unreleased Textline prototype).

### Added
- **Screenshot capture (`⌃⌥S`)** with region drag, window hover-and-click selection, `⌘A` full screen, **Capture Full Screen**, and **Capture After 3 Seconds**.
- **Inline editor** with 8 resize handles, keyboard nudging, and horizontal/vertical toolbars:
  - Drawing tools: **Arrow** (`A`), **Line** (`L`, `⇧` 45° snap), **Rectangle** (`R`, `⇧` square), and true pixel-destroying **Pixelate** (`B`).
  - 6 colors, 3 stroke widths, `⌘Z` / `⇧⌘Z` undo/redo, and `⌫` delete selected annotation.
  - **Copy** (`⌘C` / `↩`, PNG + TIFF), **Save** (`⌘S`, Retina pixel resolution & 144 DPI), **Capture Text** (`⌘T`), and **Pin** (`⌘P`).
- **Floating pinned images** with drag, scroll/pinch zoom (25–400%), opacity levels (100/75/50%), OCR, Save, and Close All.
- **Direct text & QR capture (`⌃⌥T`, `⌃⌥⇧T`)** on-device via Apple Vision, including Vietnamese with diacritics, plus **Read Text from Copied Image** and **Read Text from Image File…** (PNG, JPEG, HEIC, TIFF, first page of PDF).
- **Settings window** (Shortcuts with conflict warning, Save folder/format, Capture, Text Recognition, Screen Recording status with Quit & Reopen, Privacy, How to Use) and 7 UI languages.
