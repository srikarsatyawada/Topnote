<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="Topnote App Icon" />
</p>

<h1 align="center">Topnote</h1>

<p align="center">
  <strong>Minimal macOS menu bar app that displays your Spotify &amp; Apple Music Now Playing right beside the MacBook notch.</strong>
</p>

<p align="center">
  <a href="https://github.com/srikarsatyawada/Topnote/releases"><img src="https://img.shields.io/github/v/release/srikarsatyawada/Topnote?label=release&color=1DB954" alt="Latest Release" /></a>
  <img src="https://img.shields.io/badge/platform-macOS%2014%2B-black?logo=apple&logoColor=white" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Swift-6.0-F05138?logo=swift&logoColor=white" alt="Swift 6" />
  <img src="https://img.shields.io/badge/Spotify-Desktop%20App-1DB954?logo=spotify&logoColor=white" alt="Spotify" />
  <img src="https://img.shields.io/badge/Apple%20Music-macOS-FA243C?logo=applemusic&logoColor=white" alt="Apple Music" />
  <img src="https://img.shields.io/badge/License-Apache%202.0-blue.svg" alt="Apache 2.0 License" />
</p>

<p align="center">
  <img src="docs/screenshots/hero-menubar-notch.png" alt="Topnote in the macOS menu bar beside the MacBook notch" width="100%" />
</p>

---

## Why Topnote?

Most music menu bar widgets clutter your bar with icons, require Spotify Web API OAuth tokens, or linger around when nothing is playing. **Topnote** is a tiny, native Swift app built exclusively for **macOS** that stays completely invisible until you hit play — then shows crisp text (`Song – Artist`) right in the space beside your MacBook notch, working seamlessly with both **Spotify** and **Apple Music**.

### Features
- **Spotify & Apple Music support** — Automatically switches to whichever player is active, or filter to **Spotify only** / **Apple Music only** in Settings. Never prompts for Apple Music permission unless Music.app is actually running.
- **Notch-friendly menu bar** — Shows `Song – Artist` (or `Artist – Song` / `Song only`) with configurable max width (`100–280 pt`), smooth GPU-driven Core Animation marquee scrolling, and an optional animated 3-bar equalizer.
- **Quick interactions & zero clutter** — Right-click (or Control-click) the menu bar text to Play/Pause directly. Automatically hides when paused or closed, with an optional **Show when paused** toggle that keeps the track subtly dimmed.
- **Native mini-player popover** — Click the track text for album art with a subtle ambient tint, click-to-seek / drag-to-scrub progress bar, Previous / Play-Pause / Next, Shuffle & Repeat, and a compact volume slider with mute toggle.
- **Zero OAuth, zero polling, 100% local** — Listens to native macOS `DistributedNotificationCenter` events with strictly local artwork loading and virtually zero CPU/battery impact. No API keys, no accounts, no external servers, no telemetry.
- **Pure macOS native** — Built with Swift 6, SwiftUI, AppKit, and Core Animation. No Electron, no Dock icon (`LSUIElement`), supports **Launch at Login** via `SMAppService`.

---

## Screenshots

### Mini-Player Popover
Click the menu bar track text to control playback, scrub progress, toggle Shuffle/Repeat, and adjust volume with subtle album-art ambient tinting:

<p align="center">
  <img src="docs/screenshots/mini-player-popover.png" alt="Topnote mini-player popover" width="90%" />
</p>

### Inline Settings
Choose your player source, display format, max width, marquee scrolling, paused visibility, menu bar equalizer, and Launch at Login right from the popover:

<p align="center">
  <img src="docs/screenshots/settings-panel.png" alt="Topnote settings panel" width="90%" />
</p>

---

## Requirements

- **macOS 14.0 (Sonoma) or later** *(macOS only — Apple Silicon & Intel)*
- **Spotify Desktop App** and/or **Apple Music** (`Music.app`) for macOS

---

## Installation

### Option 1: Download Prebuilt Release (Recommended)

1. Download **`Topnote.dmg`** (or **`Topnote.zip`**) from the [Releases](https://github.com/srikarsatyawada/Topnote/releases) page.
2. Open `Topnote.dmg` and drag **Topnote.app** into your **Applications** folder.
3. Launch **Topnote** from Spotlight (`⌘ + Space → Topnote`) or `/Applications`.
4. When prompted on first playback, allow **Topnote** to control **Spotify** (and/or **Music**) — macOS Automation permission is used only locally for album art and playback controls.

> **Note on macOS Gatekeeper (Unsigned Open-Source Build)**
> Because Topnote is distributed as an open-source, ad-hoc signed app without a paid Apple Developer ID certificate, macOS may show a warning on first launch. To open it:
> - **Right-click** `Topnote.app` in `/Applications` → click **Open** → click **Open** again, **or**
> - Run in Terminal:
>   ```bash
>   xattr -cr /Applications/Topnote.app
>   ```

### Option 2: Build from Source

Requires Swift 6+ (Xcode or Apple Command Line Tools):

```bash
git clone https://github.com/srikarsatyawada/Topnote.git
cd Topnote
./scripts/bundle.sh
cp -R build/Topnote.app /Applications/
open /Applications/Topnote.app
```

---

## Tips

- **Quick Play/Pause**: **Right-click** (or Control-click) the Topnote track text in your menu bar to Play/Pause instantly without opening the popover.
- **Reposition in the menu bar**: Hold **⌘ (Command)** and drag the Topnote text in your menu bar to place it exactly where you want beside the notch. macOS remembers its position automatically.
- **Open Settings or Quit while paused**: If **Show when paused** is off and nothing is playing, simply open **Topnote** again via Spotlight (`⌘ + Space → Topnote`) to pop open the Settings / Quit panel.

---

## Development & Testing

```bash
# Run unit tests
swift test

# Build release Topnote.app bundle
./scripts/bundle.sh

# Build release Topnote.dmg, Topnote.zip, and SHA-256 checksums in dist/
./scripts/release.sh
```

See [CHANGELOG.md](CHANGELOG.md) for recent updates and bug fixes, and [CONTRIBUTING.md](CONTRIBUTING.md) for guidelines on opening pull requests.

---

## License

Licensed under the [Apache License 2.0](LICENSE).
