# Homebrew

Publish `aiprintguard.rb` in a tap such as `github.com/sarhej/homebrew-tap`.

For end users who prefer a signed `.app` without building locally, ship a **cask** that downloads a GitHub Release zip instead of this formula.

After the first tagged release, replace `sha256` in the formula with the tarball checksum from:

```bash
curl -L https://github.com/sarhej/aiprintguard/archive/refs/tags/v1.0.0.tar.gz | shasum -a 256
```