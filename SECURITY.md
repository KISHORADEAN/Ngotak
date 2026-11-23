# Security Policy

## Supported versions

| Version | Supported |
| --- | --- |
| 1.3.x | Yes |
| ≤ 1.2 | No |

Only the latest release receives security fixes.

## Reporting a vulnerability

Please **do not** open a public issue for a security problem.

Use GitHub's private vulnerability reporting on this repository
(**Security → Report a vulnerability**) if it is enabled. If the Security tab
does not offer private reporting, open a minimal public issue that says only
"security issue, please contact me" and wait for a maintainer to open a
private channel.

Include:

- Ngotak version and build number (menu bar → About Ngotak, or
  `defaults read /Applications/Ngotak.app/Contents/Info.plist CFBundleShortVersionString`)
- macOS version and architecture
- Steps to reproduce, and the impact you believe it has
- Whether the issue requires Accessibility permission to trigger

You can expect an acknowledgement within 7 days. Please allow up to 90 days
for a fix before public disclosure.

## Scope

In scope:

- The Ngotak application bundle and its code in `Sources/`
- The release scripts in `scripts/` and CI workflows in `.github/workflows/`
- Configuration import/export (`workspaces.json`, config import)
- Anything that could move, read, or expose data outside Ngotak's own
  Application Support directory

Out of scope:

- macOS itself, Accessibility (TCC) behaviour, or Mission Control
- Third-party applications that Ngotak manipulates through Accessibility
- The stability of private SkyLight/CGS symbols across macOS releases
  (documented limitation, see below)
- Issues that require an attacker to already have full local user access

## Security model

Ngotak is a local, single-user menu-bar utility.

- **No network access.** There is no networking code in the project. Verified
  by repository-wide search for `URLSession`, `NWConnection`, `socket`,
  `CFStream`, and `http(s)://` URLs in `Sources/`: no matches.
- **No telemetry or analytics.** No third-party SDKs, no crash reporting, no
  identifiers.
- **Accessibility permission** is the primary privilege. It is required to
  move and resize other applications' windows. Ngotak requests it at first
  launch and never requests any other privacy permission (no Screen
  Recording, Camera, Microphone, Contacts, Automation, or Full Disk Access).
- **Local data only** in `~/Library/Application Support/Ngotak/`. See
  [PRIVACY.md](PRIVACY.md) for exactly what is stored.
- **One external process:** `/bin/launchctl` with fixed arguments, used to
  register/unregister the LaunchAgent for "Launch at Login". No shell is
  involved and no user-controlled string is passed to it.
- **No dynamic library loading from user-writable paths.** The only `dlopen`
  calls target the running process and the system's private SkyLight
  framework.

## Private API disclosure

Spaces integration (`Sources/Ngotak/Spaces.swift`) uses undocumented SkyLight
symbols (`CGSCopyManagedDisplaySpaces`, `CGSAddWindowsToSpaces`, and similar).
These are resolved at runtime, gated to macOS 13 and later, and every call site
returns `false` when a symbol is missing. They are not guaranteed stable
across macOS releases, and Apple does not support their use. They cannot be
used to read user data — they only move windows between Spaces and report
Space identifiers.

If a future macOS removes these symbols, Spaces features stop working; window
snapping, resizing, hotkeys, profiles, stash, and throw continue to work.

## Release integrity

When an official build is published, it is Developer ID signed,
hardened-runtime enabled, notarized by Apple, and stapled. No such release
exists yet; the current `dist/` artifact is an unsigned development build.
Verify a published download with:

```sh
codesign --verify --strict --verbose=2 /Applications/Ngotak.app
spctl -a -vv --type execute /Applications/Ngotak.app
shasum -a 256 -c SHA256SUMS.txt
```

If `spctl` does not report `source=Notarized Developer ID`, the build is not
an official release.
