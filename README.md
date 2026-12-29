# AIPrintGuard

Local macOS guard against AI apps fingerprinting this machine.

AIPrintGuard scans installed apps for hidden device-inspection payloads, leftover loader strings, and related native capabilities. It alerts on findings and can quarantine a confirmed scanner payload after you confirm.

**Repository:** [github.com/sarhej/aiprintguard](https://github.com/sarhej/aiprintguard)

## Requirements

- macOS 14 or later
- Xcode 15+ / Swift 6 (to build from source)

## Install from git

```bash
git clone https://github.com/sarhej/aiprintguard.git
cd aiprintguard
swift test
./Scripts/build-app.sh
open dist/AIPrintGuard.app
```

The menu bar app scans `/Applications` and `~/Applications`. Scan results are stored locally only.

## CLI

```bash
swift build -c release --product aiprintguard-cli
.build/release/aiprintguard-cli scan
```

JSON output:

```bash
.build/release/aiprintguard-cli scan --json
```

## Homebrew

Recipes live in the separate tap **[sarhej/homebrew-tap](https://github.com/sarhej/homebrew-tap)** (not in this repo’s default install path).

```bash
brew tap sarhej/tap
brew install aiprintguard
```

That builds the menu bar app and CLI on your Mac (requires Xcode). Source template: `packaging/homebrew/aiprintguard.rb`.

For a one-click `.app` install, add a **cask** that points at a signed GitHub Release build.

## Disclaimer

AIPrintGuard is an independent tool. It is not affiliated with Anthropic, OpenAI, or other vendors. Detection rules describe public reports about specific app versions. Quarantine modifies app bundles and can invalidate code signatures; restore or reinstall from the vendor if needed.

## Limits

This release detects and quarantines scanner payloads locally. It does not intercept HTTPS or trace syscalls.

## License

MIT — see [LICENSE](LICENSE).