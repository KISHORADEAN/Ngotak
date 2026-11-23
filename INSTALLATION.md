# Installing Ngotak

Ngotak requires **macOS 13 Ventura or later**. The current release is built
for **Apple Silicon (arm64)**; see [Known limitations](#known-limitations).

## From a published release

> If the releases page has no `v1.3.0` asset yet, build from source below. A
> DMG found only in `dist/` is an unsigned development artifact; do not
> redistribute it.

1. Download `Ngotak-1.3.0.dmg` and its `SHA256SUMS.txt`.
2. Verify the download (optional but recommended):

   ```sh
   shasum -a 256 -c SHA256SUMS.txt
   ```

3. Double-click the DMG to open it.
4. Drag **Ngotak** onto the **Applications** shortcut.
5. Eject the DMG.
6. Open **Ngotak** from Applications. It has no Dock icon — it lives in the
   menu bar (a split-rectangle icon).
7. Grant Accessibility permission when asked (see below).
8. Quit and reopen Ngotak after granting permission. macOS applies the grant
   to the running process only after a relaunch.

> If macOS says the app "cannot be opened because the developer cannot be
> verified", the build is not an official notarized release. Do not bypass
> Gatekeeper for an official download; re-download from the release page.

## First launch

Ngotak opens its Settings window on a manual launch so it is obvious that it
started. Launching from the login item (`--background`) stays quiet.

## Accessibility permission

Ngotak cannot move windows without it.

1. When prompted, click **Open Settings**.
2. In **System Settings → Privacy & Security → Accessibility**, enable
   **Ngotak**.
3. Quit Ngotak from the menu bar and open it again.
4. Verify with menu bar → **Check Accessibility Permission…**.

If Ngotak is not listed, use the **+** button and add
`/Applications/Ngotak.app`. If you rebuild the app yourself, macOS treats the
new build as a different app and you must grant permission again.

## Launch at Login

Enable it in **Settings → General → Launch at Login**. Ngotak installs
`~/Library/LaunchAgents/com.ngotak.app.plist` and starts with `--background`.
Disabling removes the file. If you move the app after enabling it, toggle the
setting off and on so the stored path is refreshed.

## Upgrading

1. Quit Ngotak.
2. Replace `/Applications/Ngotak.app` with the new version.
3. Open it and confirm Accessibility is still granted. If window actions stop
   working, remove Ngotak from the Accessibility list, add it again, and
   relaunch.

Your settings, layouts, workspaces, and todo list are kept in
`~/Library/Application Support/Ngotak/` and survive upgrades.

## Uninstalling

1. Turn off **Launch at Login** (otherwise a stale login item remains).
2. Quit Ngotak.
3. Delete `/Applications/Ngotak.app`.
4. Optional, to remove all data:

   ```sh
   rm -rf ~/Library/Application\ Support/Ngotak
   ```

5. Optional: remove Ngotak from **System Settings → Privacy & Security →
   Accessibility**.

## Building from source

```sh
git clone <repository>
cd Ngotak
swift build -c release          # build only
./build.sh                      # build + package dist/Ngotak.app (ad-hoc signed)
swift test                      # 59 unit tests
```

No Xcode project is required; the command line tools are enough. Signing and
notarization scripts are in `scripts/` and need a Developer ID certificate —
see `scripts/README-signing.md`.

## Known limitations

- **Apple Silicon only** in the current artifact (`arm64`). Intel Macs need a
  universal build (`swift build --arch arm64 --arch x86_64`); this has not
  been produced or tested for 1.3.
- **Spaces features depend on private APIs** and may stop working on a future
  macOS. See [SECURITY.md](SECURITY.md#private-api-disclosure).
- Some applications ignore Accessibility resize requests (fixed-size windows,
  apps with custom window chrome). Ngotak cannot override that.
