<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="Topnote App Icon" />
</p>

<h1 align="center">Topnote</h1>

<p align="center">
  <strong>Minimal macOS menu bar app that displays your Spotify Now Playing right beside the MacBook notch.</strong>
</p>

<p align="center">
  <a href="https://github.com/srikarsatyawada/Topnote/releases"><img src="https://img.shields.io/github/v/release/srikarsatyawada/Topnote?label=release&color=1DB954" alt="Latest Release" /></a>
  <img src="https://img.shields.io/badge/platform-macOS%2014%2B-black?logo=apple&logoColor=white" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Swift-6.0-F05138?logo=swift&logoColor=white" alt="Swift 6" />
  <img src="https://img.shields.io/badge/Spotify-Desktop%20App-1DB954?logo=spotify&logoColor=white" alt="Spotify" />
  <img src="https://img.shields.io/badge/License-Apache%202.0-blue.svg" alt="Apache 2.0 License" />
</p>

<p align="center">
  <img src="docs/screenshots/hero-menubar-notch.png" alt="Topnote in the macOS menu bar beside the MacBook notch" width="100%" />
</p>

---

## Why Topnote?

Most Spotify menu bar widgets clutter your bar with icons, require Spotify Web API OAuth tokens, or linger around when nothing is playing. **Topnote** is a tiny, native Swift app built exclusively for **macOS** that stays completely invisible until you hit play — then shows crisp text (`Song – Artist`) right in the space beside your MacBook notch.

### Features
- **Notch-friendly text-only menu bar** — Shows `Song – Artist` (or `Artist – Song` / `Song only`) with configurable max width (`100–280 pt`) and smooth optional marquee scrolling so long titles never get pushed behind the notch.
- **Zero clutter when idle** — Automatically hides from the menu bar whenever Spotify is paused or closed.
- **Native mini-player popover** — Click the track text to view album art, track/artist/album info, live progress bar, and Previous / Play-Pause / Next controls.
- **Zero OAuth, zero polling, 100% local** — Listens to Spotify's native macOS `DistributedNotificationCenter` events for instant updates with virtually zero CPU/battery impact. No Spotify API keys, no accounts, no telemetry.
- **Pure macOS native** — Built with Swift 6, SwiftUI, and AppKit. No Electron, no Dock icon (`LSUIElement`), supports **Launch at Login** via `SMAppService`.

---

## Screenshots

### Mini-Player Popover
Click the menu bar track text to control playback and view album artwork:

<p align="center">
  <img src="docs/screenshots/mini-player-popover.png" alt="Topnote mini-player popover" width="90%" />
</p>

### Inline Settings
Customize display format, max width, marquee scrolling, and Launch at Login right from the popover:

<p align="center">
  <img src="docs/screenshots/settings-panel.png" alt="Topnote settings panel" width="90%" />
</p>

---

## Requirements

- **macOS 14.0 (Sonoma) or later** *(macOS only — Apple Silicon & Intel)*
- **Spotify Desktop App** for macOS

---

## Installation

### Option 1: Download Prebuilt Release (Recommended)

1. Download **`Topnote.dmg`** (or **`Topnote.zip`**) from the [Releases](https://github.com/srikarsatyawada/Topnote/releases) page.
2. Open `Topnote.dmg` and drag **Topnote.app** into your **Applications** folder.
3. Launch **Topnote** from Spotlight (`⌘ + Space → Topnote`) or `/Applications`.
4. When prompted on first playback, allow **Topnote** to control **Spotify** (macOS Automation permission — used only to fetch album art and run Play/Pause/Next/Previous).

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

- **Reposition in the menu bar**: Hold **⌘ (Command)** and drag the Topnote text in your menu bar to place it exactly where you want beside the notch. macOS remembers its position automatically.
- **Open Settings or Quit while Spotify is paused**: Since Topnote hides completely when nothing is playing, simply open **Topnote** again via Spotlight (`⌘ + Space → Topnote`) to pop open the Settings / Quit panel.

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
