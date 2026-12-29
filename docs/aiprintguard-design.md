# AIPrintGuard design

AIPrintGuard is a local macOS app that detects undisclosed AI device fingerprinting, alerts the user, and can quarantine a confirmed scanner payload.

This is the production design for the first release. The app reads installed applications on this Mac. It does not intercept HTTPS, inject into other processes, spoof hardware identifiers, or upload scan results.

## Product

- Name: AIPrintGuard
- Bundle id: `app.aiprintguard.AIPrintGuard`
- Form: menu bar app with a findings window
- Data: local only, under `~/Library/Application Support/AIPrintGuard/`

## Detection model

A finding is a scored result for one installed app. Evidence is collected first. Severity is assigned after all collectors finish.

Critical requires one of:

- a known scanner payload file, such as `umber-finch.bin`
- an affected app version plus active loader strings such as `sendUmberFinch` or `umber-finch`

Warning is an affected version with no payload.

Info is leftover strings such as `device_check_unavailable` or `device_check_token` on a patched build, or native imports that can fingerprint a Mac.

Clean is a patched known app with no payload and no active loader. Unknown apps with no matching evidence are omitted from the findings list.

Native imports alone never produce Critical. Current Claude Desktop still imports IOKit, `sysctlbyname`, and `CGEventSourceCounterForEventType` for ordinary desktop and Computer Use features.

## Version policy for Claude Desktop

Patched when any of these is true:

- version `>= 20.3155.2`
- version `>= 19.39161.8` and `< 20.0.0`

Affected otherwise, including `20.3155.1` and `19.39161.7`.

Malformed versions are not patched.

## Collectors

1. Inventory walks `/Applications` and `~/Applications` for top-level `.app` bundles.
2. Identity reads `Info.plist`, version, and code signature.
3. File scanner searches the bundle for payload names from the rule pack and hashes matches with SHA-256.
4. ASAR scanner parses Electron archives and searches packed content for loader and leftover strings.
5. Mach-O scanner records fingerprinting-related dylibs and undefined symbols from native addons and the main executable.
6. FSEvents watches Applications folders and rescans after bundle changes.

## ASAR

Electron ASAR layout used here:

- little-endian pickle header
- JSON index of files
- concatenated file bytes

A corrupt archive becomes a scan error for that app. The rest of the scan continues.

## Quarantine

Quarantine runs only after explicit confirmation.

1. Hash and copy only regular files through `O_NOFOLLOW` file descriptors. Symlinks are rejected.
2. Compare the live hash to the scan-time SHA-256 before moving anything.
3. Write the vault index record before deleting the original payload.
4. Remove the original payload.
5. Recheck the app signature and update the record if the bundle is now invalid.
6. Tell the user the vendor app may refuse to launch until the official updater restores a clean bundle.

Restore verifies the vault hash, writes the original path, then removes the vault copy.

## Rule packs

Rule packs are JSON. The first pack is Claude Desktop. Later packs can add bundle ids, payload names, loader strings, leftover strings, patched versions, and the vendor download URL.

## Persistence

`last-scan.json` stores scan time, app identity, severity, evidence titles, hashes, and error messages. It does not store chats, cookies, tokens, or account identifiers.

## UI states

- Idle: last completed scan, or no scan yet
- Scanning: a scan is running
- Finding: the last scan contains Warning or Critical results

The findings window lists those real results, shows evidence, and offers quarantine, restore, and the vendor update page. A full-width scan criticality bar sits above the split view and shows the highest severity plus counts for Critical, Warning, Info, and Clean. The sidebar lists app name, version, and severity badge. Meaning, evidence, and actions stay in the detail pane.

## Limits

- No Endpoint Security client
- No Network Extension
- No TLS proxy
- No runtime syscall tracing
- Path-level blocking of `device_check_token` is out of this release because that call shares the Anthropic API host with normal Claude traffic
