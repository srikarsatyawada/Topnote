---
trigger: always_on
---

# Topnote Commit & Changelog Workflow

- On **every commit** to Topnote, add a very short, clear bullet entry to `CHANGELOG.md` summarizing the changes and bug fixes (under `[Unreleased]` or the new version heading if cutting a release).
- When cutting a new version tag (`vX.Y.Z`):
  1. Move the bullets under a `## [vX.Y.Z] - YYYY-MM-DD` heading in `CHANGELOG.md` (matching what `.github/workflows/release.yml` extracts for GitHub Release notes).
  2. Bump `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist`.
  3. Create the local git tag `vX.Y.Z`.
- **Never run `git push`** automatically — leave commits and tags ready locally so the user can click **Push origin** in GitHub Desktop.
