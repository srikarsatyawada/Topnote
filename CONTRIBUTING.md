# Contributing to Topnote

Thanks for your interest in contributing to **Topnote**! Topnote is a lightweight, native macOS-only Swift app with zero third-party dependencies.

## Development Setup

- **macOS 14.0+**
- **Swift 6.0+** (via Xcode or Apple Command Line Tools)
- **Spotify Desktop App** for macOS

## Running Locally

```bash
# Run unit tests
swift test

# Build release Topnote.app bundle
./scripts/bundle.sh

# Launch the built app
open build/Topnote.app
```

## Pull Request Guidelines

1. Keep the app **macOS-native** and **zero-dependency** unless there is a strong reason otherwise.
2. Add or update unit tests in `Tests/TopnoteTests/` for any model, parser, or preference logic changes.
3. Ensure `swift test` and `./scripts/bundle.sh` succeed with zero warnings before opening a PR.
4. Keep PRs focused and include screenshots or a short clip for any UI changes.
