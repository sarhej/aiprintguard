# Homebrew tap

Homebrew does **not** read this folder automatically. Copy the formula into a tap repository:

| App repo | Tap repo (create on GitHub) | User command |
|----------|----------------------------|--------------|
| `sarhej/aiprintguard` | `sarhej/homebrew-tap` | `brew tap sarhej/tap` |

Layout in the tap:

```text
homebrew-tap/
  Formula/
    aiprintguard.rb    # copy from this directory, set url + sha256 for each release
```

After tagging `v1.0.0` on the app repo:

```bash
curl -L https://github.com/sarhej/aiprintguard/archive/refs/tags/v1.0.0.tar.gz | shasum -a 256
```

Put that checksum in `sha256` in `Formula/aiprintguard.rb`.

For a download-only `.app` (no local Swift build), add `Casks/aiprintguard.rb` pointing at a signed GitHub Release zip.