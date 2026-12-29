# AIPrintGuard test cases

These cases are written before implementation. The final app must pass every case. Fixture bundles are test inputs only. The app UI never shows fixture or placeholder findings.

## Inventory and identity

| ID | Case | Expected |
|---|---|---|
| T01 | Inventory `/Applications` and `~/Applications` | Discovers top-level `.app` bundles, including `/Applications/Claude.app` when present |
| T02 | Read identity of a real bundle | Returns bundle id, version, path, and signer |
| T03 | Non-app files and nested helpers | Ignores non-app files. Nested helper apps are not separate top-level products |
| T04 | Missing Applications folder | Returns an empty list and does not crash |

## Version compare

| ID | Case | Expected |
|---|---|---|
| T05 | `20.3155.1` vs patched stable `20.3155.2` | Below patched |
| T06 | `20.3155.2` | Patched stable |
| T07 | `20.9373.0` | Patched latest |
| T08 | `19.39161.8` | Patched staggered |
| T09 | `19.39161.7` | Below patched staggered |
| T10 | Malformed version strings | No crash. Not treated as patched |

## Payload and strings

| ID | Case | Expected |
|---|---|---|
| T11 | Fixture contains `umber-finch.bin` | Payload found and SHA-256 recorded |
| T12 | ASAR contains `sendUmberFinch`, `umber-finch`, `device_check_token` | All three strings found |
| T13 | Only leftover `device_check_unavailable` | Info, not Critical |
| T14 | Patched version, leftover strings, no payload | Info |
| T15 | Affected version plus active loader strings | Critical |
| T16 | Patched version, payload missing | Not Critical |
| T17 | Corrupt ASAR in one app, valid second app | Scan error on the corrupt app. Other apps still scan |

## Native capability scan

| ID | Case | Expected |
|---|---|---|
| T18 | Binary imports IOKit, `sysctlbyname`, `CGEventSourceCounterForEventType` | Those imports are recorded |
| T19 | Native fingerprinting imports alone | Info |
| T20 | Binary with none of those imports | No capability finding |

## Scoring

| ID | Case | Expected |
|---|---|---|
| T21 | Critical rule | Critical only for payload, or affected version plus active loader |
| T22 | Affected version, no payload | Warning |
| T23 | Patched version, no payload, no active loader | Clean, unless leftover strings or capabilities raise Info |
| T24 | Mixed findings | Sorted Critical, Warning, Info, Clean |

## Watcher

| ID | Case | Expected |
|---|---|---|
| T25 | Payload dropped into a watched bundle | Rescan runs and reports Critical |
| T26 | Payload removed after update | Rescan clears Critical |

## Quarantine

| ID | Case | Expected |
|---|---|---|
| T27 | Confirmed quarantine | Vault copy stores original path, hash, and timestamp |
| T28 | Quarantine without confirmation | Refused. Original file stays in place |
| T29 | After quarantine | Original payload path is gone and finding updates |
| T30 | Restore | Same bytes return to the original path |
| T31 | Restore with missing vault copy or hash mismatch | Fails safely. No partial restore |
| T32 | Quarantine inside a signed fixture app | Records that the code signature is now invalid |

## Signature and permissions

| ID | Case | Expected |
|---|---|---|
| T33 | `/Applications/Claude.app` | Signature reported valid, signer Anthropic |
| T34 | Unsigned fixture | Reported unsigned |
| T35 | Unreadable app contents | Permission finding, no crash |

## Live Mac checks

| ID | Case | Expected |
|---|---|---|
| T36 | Current `/Applications/Claude.app` | Not Critical |
| T37 | Current Claude leftover `device_check_*` strings | Info at most |
| T38 | Full scan of this Mac | Completes and writes a local result file |

## App behavior

| ID | Case | Expected |
|---|---|---|
| T39 | Menu bar status | Idle, scanning, and finding states come from real scan results |
| T40 | Findings window | Lists real findings only |
| T41 | Update action | Opens the vendor download URL from the matching rule pack |
| T42 | Stored scan data | Contains no chat content, tokens, or account data |
| T43 | Scan criticality layout | Highest severity and Critical/Warning/Info/Clean counts stay readable in a full-width bar above the findings list |
