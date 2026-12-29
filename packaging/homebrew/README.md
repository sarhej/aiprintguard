# Homebrew

Install for users:

```bash
brew tap sarhej/tap
brew install aiprintguard
```

That downloads the **prebuilt** `aiprintguard-macos-arm64.tar.gz` from [GitHub Releases](https://github.com/sarhej/aiprintguard/releases). It does not compile Swift inside Homebrew.

## Maintainer layout

| Repository | Role |
|------------|------|
| `sarhej/aiprintguard` | App source, `./Scripts/make-release-tarball.sh`, release assets |
| `sarhej/homebrew-tap` | **`Formula/aiprintguard.rb`** — canonical recipe users actually install |

`aiprintguard.rb` in this folder is a **mirror** of the tap; when you release, update **both** (or tap only, then copy back here).

Full steps: [docs/release-and-homebrew.md](../../docs/release-and-homebrew.md).