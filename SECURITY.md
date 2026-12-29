# Security

## Reporting issues

If you find a security problem in AIPrintGuard itself, open a private report via GitHub Security Advisories on [sarhej/aiprintguard](https://github.com/sarhej/aiprintguard) or contact the maintainer through your usual channel.

## What AIPrintGuard does on your Mac

- Reads installed `.app` bundles under `/Applications` and `~/Applications`.
- Writes scan results to `~/Library/Application Support/AIPrintGuard/`.
- Quarantine moves a **confirmed scanner payload file** into a local vault only after you confirm in the UI.

It does not upload scan data, intercept HTTPS, or inject into other processes.

## Quarantine risk

Quarantine removes a payload file from a vendor app bundle. The app code signature may break and the vendor app may refuse to launch until restored or reinstalled from the vendor.