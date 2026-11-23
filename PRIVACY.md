# Privacy

Ngotak is a local-first macOS utility. It has no servers, no accounts, and no
network code.

This document describes what the code actually does, not an aspiration. Every
claim below can be checked in the repository.

## Summary

| Question | Answer |
| --- | --- |
| Does Ngotak send data anywhere? | **No.** There is no networking code. |
| Telemetry, analytics, crash reporting? | **None.** No third-party SDKs. |
| Cloud dependency for Ngotak Intelligence? | **No.** Rules and suggestions are computed on-device. |
| Are window titles read? | **Yes**, through Accessibility, to match saved layouts and workspaces. |
| Are window titles transmitted? | **No.** They are stored only on this Mac. |
| Does it collect app usage? | It stores which apps were in a saved layout, locally, only when you save one. |

## Network

There is no network access. A repository-wide search of `Sources/` for
`URLSession`, `NSURLConnection`, `NWConnection`, `Network.framework`,
`CFStream`, `socket(`, `WebSocket`, and `http://` / `https://` returns no
matches.

Consequences:

- Ngotak works with the network disabled.
- There is no update check. Updates are manual downloads.
- There is no way for the developer to see how you use the app.

## What is stored, and where

All data lives in `~/Library/Application Support/Ngotak/` (directory mode
`0700`). Files are written atomically.

| File | Contents | Why |
| --- | --- | --- |
| `config.json` | Preferences: shortcuts, snap behaviour, gaps, menu bar icon, per-app rules, Intelligence settings, window titles used by your own rules | To restore your setup |
| `workspaces.json` | Saved workspace profiles, including bundle identifiers and **window titles** of the windows they captured | To find the same windows again on restore |
| `layouts.json` | Saved layouts: window frames, bundle identifiers, window titles | To restore window positions |
| `todo.json` | The text of your floating todo list | To persist the list |

`config.json`, `workspaces.json`, and `layouts.json` are created by normal
preference writes; `todo.json` is written with mode `0600`.

Uninstalling Ngotak does not delete this folder. Remove it manually if you want
a clean slate:

```sh
rm -rf ~/Library/Application\ Support/Ngotak
```

Ngotak also installs `~/Library/LaunchAgents/com.ngotak.app.plist` **only if**
you enable "Launch at Login". It contains the app's executable path and is
removed when you turn the setting off.

macOS stores Ngotak's Accessibility grant in the system TCC database. That is
managed by macOS, not by Ngotak; revoke it in System Settings → Privacy &
Security → Accessibility.

## Accessibility and window data

To move windows, Ngotak must read their position, size, and — for layout and
workspace matching — their title. This happens in memory through the
Accessibility API.

Window titles are:

- read only for windows of applications you interact with or save
- stored only when you explicitly save a layout or workspace profile
- never transmitted, logged to a remote service, or shared with other apps

Ngotak does not read window contents, take screenshots, or use Screen
Recording. Ngotak Intelligence makes suggestions from the frontmost app, window
geometry, and your saved preferences — all on-device.

## Logging

`print()` output goes to stderr/stdout and is visible only if you launch the
binary from a terminal or read the system log. It contains operational
messages such as "registered 49 hotkeys" and error strings. It does not
include window titles or file contents.

## Children's privacy

Ngotak collects no personal data from anyone, including children.

## Changes

If a future version adds networking (for example an update feed), this
document and [SECURITY.md](SECURITY.md) must be updated in the same change,
and the change must be called out in the release notes.

## Contact

Open an issue on the repository for privacy questions. For vulnerabilities,
use the private reporting process in [SECURITY.md](SECURITY.md).
