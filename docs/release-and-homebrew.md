# Releases and Homebrew

## Two install paths

| Path | Who | What happens |
|------|-----|----------------|
| **Git** | Developers | Clone, `swift test`, `./Scripts/build-app.sh` — compiles on your Mac (Xcode required). |
| **Homebrew** | End users (Apple silicon) | `brew tap sarhej/tap && brew install aiprintguard` — downloads a **prebuilt tarball** from GitHub Releases. No compile in Brew. |

The live formula is **[sarhej/homebrew-tap/Formula/aiprintguard.rb](https://github.com/sarhej/homebrew-tap/blob/main/Formula/aiprintguard.rb)**. The copy under `packaging/homebrew/` in this repo is a maintained mirror for reviewers and release notes.

Homebrew does **not** build from source today: Swift 6 + Homebrew’s install sandbox fails while compiling `Package.swift`. Source builds belong in git/Xcode, not inside `brew install`.

## Cut a release (maintainer)

1. Tag and push:

   ```bash
   git tag -a v1.0.x -m "Release v1.0.x"
   git push origin v1.0.x
   ```

2. Build the arm64 distribution artifact:

   ```bash
   ./Scripts/build-app.sh
   ./Scripts/make-release-tarball.sh
   ```

   This writes `dist/aiprintguard-macos-arm64.tar.gz` (app + CLI + rule bundle).

3. Create or update the GitHub Release and upload the tarball:

   ```bash
   gh release create v1.0.x --title "v1.0.x" --notes "..." dist/aiprintguard-macos-arm64.tar.gz
   # or: gh release upload v1.0.x dist/aiprintguard-macos-arm64.tar.gz
   ```

4. Update the tap formula **version**, **url**, and **sha256**:

   ```bash
   shasum -a 256 dist/aiprintguard-macos-arm64.tar.gz
   ```

   Edit `Formula/aiprintguard.rb` in **homebrew-tap**, commit, push. Users get it via `brew update && brew upgrade aiprintguard`.

## Intel Macs

The Brew formula is **arm64-only** for now. Intel users should install from git (build locally) until an `aiprintguard-macos-x64.tar.gz` asset and formula stanza exist.

## Optional next step

Add a GitHub Actions workflow on tag push that runs `swift test`, `build-app.sh`, `make-release-tarball.sh`, and attaches the tarball to the release automatically.