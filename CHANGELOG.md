# Changelog

Short summary of notable changes and bug fixes in **Topnote**.

## [v2.0.0] - 2026-12-19

### Added
- Added Apple Music multi-player support alongside Spotify with automatic active-player switching, a Player source setting (Auto / Spotify only / Apple Music only), and strictly local artwork loading.
- Added compact volume slider with mute toggle, Shuffle and Repeat buttons, and subtle album-art ambient tint to the mini-player popover.
- Added right-click on the menu bar track text to Play/Pause directly, plus optional "Show when paused" (dimmed) and animated menu bar equalizer settings.
- Updated README and screenshots to showcase v2.0.0 multi-player, mini-player, and menu bar features.

### Fixed
- Fixed extra vertical padding in the mini-player popover caused by placing the ambient background `GeometryReader` inside a `ZStack` instead of `.background`.

## [v1.1.0] - 2026-12-19

### Added
- Interactive click-to-seek and drag-to-scrub progress bar in the mini-player popover with hover thumb and live timestamp preview.

## [v1.0.1] - 2026-12-19

### Fixed
- Fixed menu bar marquee randomly freezing or stuttering under App Nap, Space switches, and window focus changes by replacing SwiftUI's `TimelineView` with a GPU-driven Core Animation `CALayer` strip.
- Fixed seamless marquee looping so long track titles scroll continuously without pausing or disappearing between cycles.
- Prevented redundant status bar label rebuilds when track progress ticks while the mini-player popover is open.

## [v1.0.0] - 2026-12-19

### Added
- Initial macOS release of Topnote: notch-friendly Spotify Now Playing menu bar text, mini-player popover with album art and playback controls, inline settings, custom app icon, and Launch at Login.
