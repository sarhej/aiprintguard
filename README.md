# AIPrintGuard

Local macOS guard against AI apps fingerprinting this machine.

AIPrintGuard scans installed apps for hidden device-inspection payloads, leftover loader strings, and related native capabilities. It alerts on findings and can quarantine a confirmed scanner payload after you confirm.

**Repository:** [github.com/sarhej/aiprintguard](https://github.com/sarhej/aiprintguard)

## Requirements

- macOS 14 or later
- Xcode 15+ / Swift 6 (to build from source)

## Install from git (build on your Mac)

```bash
git clone https://github.com/sarhej/aiprintguard.git
cd aiprintguard
swift test
./Scripts/build-app.sh
open dist/AIPrintGuard.app
```

Requires **Xcode 15+ / Swift 6**. The menu bar app scans `/Applications` and `~/Applications`. Scan results are stored locally only.

## CLI

```bash
swift build -c release --product aiprintguard-cli
.build/release/aiprintguard-cli scan
```

JSON output:

```bash
.build/release/aiprintguard-cli scan --json
```

## Homebrew (Apple silicon, prebuilt)

```bash
brew tap sarhej/tap
brew install aiprintguard
```

The formula lives in **[sarhej/homebrew-tap](https://github.com/sarhej/homebrew-tap)**. It installs a **prebuilt tarball** from [GitHub Releases](https://github.com/sarhej/aiprintguard/releases) (no Xcode, no compile during `brew install`). Commands: `aiprintguard`, `aiprintguard-cli`.

**Intel Macs:** use the git install path until an x64 release artifact exists.

Maintainers: [docs/release-and-homebrew.md](docs/release-and-homebrew.md).

## Disclaimer

AIPrintGuard is an independent tool. It is not affiliated with Anthropic, OpenAI, or other vendors. Detection rules describe public reports about specific app versions. Quarantine modifies app bundles and can invalidate code signatures; restore or reinstall from the vendor if needed.

## Limits

This release detects and quarantines scanner payloads locally. It does not intercept HTTPS or trace syscalls.

## License

MIT — see [LICENSE](LICENSE).