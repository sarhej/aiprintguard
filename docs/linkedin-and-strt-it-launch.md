# LinkedIn launch copy + strt.it coding task

**strt.it:** https://strt.it/aiprintguard/

**LinkedIn (use on strt.it and in comments):** https://www.linkedin.com/posts/cto-mentor-architect_i-was-unhappy-with-claude-collecting-too-ugcPost-7543696646396796929-W0jv/

(Post id `7543696646396796929` is stable; avoid `feed/update/urn:li:activity:…` for public links — often 404 when logged out.)

---

## LinkedIn post (main — attach your screenshots)

Recent reports about Claude Desktop and hidden device fingerprinting pushed me to ship something practical: **AIPrintGuard**.

It is a small **macOS menu bar app** that scans installed apps for known fingerprinting payloads and loader strings, shows severity, and lets you **quarantine a confirmed scanner file** after you confirm. Everything stays **on your Mac** — no cloud upload, no HTTPS interception.

The screenshots show a live scan on my machine (INFO on patched Claude — leftover strings and native capability, not an active payload).

**How to install:** see the **first comment** (LinkedIn breaks install links in the post body).

More context and what we are building next: **https://strt.it/aiprintguard/**

#macOS #security #privacy #opensource #AIPrintGuard

---

## LinkedIn — first comment (install + links)

Paste this as comment #1 right after publishing.

```text
Install on macOS 14+

Apple silicon — Homebrew (prebuilt, no Xcode):
brew tap sarhej/tap
brew install aiprintguard

Then run: aiprintguard   (menu bar app)
CLI scan:  aiprintguard-cli scan

Build from source (Xcode / Swift 6):
git clone https://github.com/sarhej/aiprintguard.git
cd aiprintguard
./Scripts/build-app.sh
open dist/AIPrintGuard.app

Source + docs:
https://github.com/sarhej/aiprintguard

Homebrew tap:
https://github.com/sarhej/homebrew-tap

strt.it write-up / task:
https://strt.it/aiprintguard/

Independent tool — not affiliated with Anthropic or other vendors. Quarantine can break an app signature; restore or reinstall from the vendor if needed.
```

---

## strt.it — coding task (paste into your tracker)

**Title:** AIPrintGuard — open-source macOS anti–AI-fingerprint guard (maintain + ship)

**Type:** Product / engineering  
**Priority:** Normal  
**Owner:** Sergej (sarhej)  
**Public links:** https://github.com/sarhej/aiprintguard · https://github.com/sarhej/homebrew-tap  
**LinkedIn:** cross-link from launch post (screenshots in post; install in first comment)

### Summary

AIPrintGuard is a local macOS utility that detects undisclosed AI-related device fingerprinting in installed apps (first rule pack: Claude Desktop / Umber Finch), reports criticality, and supports optional payload quarantine. v1.0.1 is public with git + Homebrew (arm64 tarball) install paths.

### Goals

1. Keep detection rules and severity model accurate as vendor builds change.
2. Make install trustworthy for non-developers (signed/notarized releases, CI).
3. Document limits clearly (no MITM, local-only data).

### Reference

- Design: `docs/aiprintguard-design.md`
- Tests: `docs/aiprintguard-test-cases.md`
- Releases / Brew: `docs/release-and-homebrew.md`

### Backlog (coding)

| Item | Notes |
|------|--------|
| GitHub Actions on tag | `swift test`, `build-app.sh`, `make-release-tarball.sh`, attach to Release |
| Apple code signing + notarization | For Gatekeeper-friendly `.app` outside `brew`/`open` |
| Intel / x64 Homebrew artifact | `aiprintguard-macos-x64.tar.gz` + formula stanza |
| Rule packs v2 | Additional apps / vendors as JSON packs |
| strt.it landing | Short public page mirroring README install + disclaimer |

### Definition of done (this task phase)

- [ ] strt.it page or task URL live and linked from LinkedIn comment
- [ ] CI green on `main` for `swift test`
- [ ] Next release checklist exercised once (tag → tarball → homebrew-tap `sha256`)

### Disclaimer (public)

Independent tool; not affiliated with Anthropic. Quarantine modifies app bundles and may invalidate signatures.